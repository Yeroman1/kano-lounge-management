-- Migration 0022: Phase 11 - Admin Dashboard & Reports
--
-- Centralizes every reporting definition in parameterized, read-only SQL
-- functions so the dashboard, report endpoints, and exports share one set of
-- calculations. All timestamps are filtered on half-open UTC instants
-- [p_from, p_to); the Express layer converts Africa/Addis_Ababa (UTC+3)
-- calendar dates and presets into those bounds.
--
-- Definitions (mirrored in docs/phase-11/report-definitions.md):
--   * Sales / issued value = SUM(fulfillment_issue_items.line_total) for issues
--     created in range. This is NOT orders.total_amount (ordered value).
--   * Payments received = ledger credits with entry_type = 'credit_settlement'.
--     No settlement-writing workflow exists yet, so this is normally 0.
--   * Outstanding waiter debt = current waiter_account_balances view values
--     (all-time debits - all-time credits; independent of the selected range).
--   * Completed order = orders.status = 'served'.
--   * Pending order = orders.status IN ('open','in_progress','ready').
--   * Fulfilled order = orders.status IN ('collected','served').
--   * Low stock = threshold > 0 AND quantity_on_hand <= threshold.
--   * Out of stock = quantity_on_hand = 0.
--   * Production totals use completed batches; net finished = actual - wastage.
--   * Quantities are never summed across different items/units.
--
-- All functions are SECURITY DEFINER, revocable, and granted to service_role
-- only; the Express backend enforces admin-only access after authentication.

-- ---------------------------------------------------------------------------
-- 1. Supporting indexes for reporting date-range scans
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_orders_created_at
  ON public.orders (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_order_items_department_snapshot
  ON public.order_items (department_snapshot);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issues_created_at
  ON public.fulfillment_issues (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issue_items_product
  ON public.fulfillment_issue_items (product_id);

CREATE INDEX IF NOT EXISTS idx_production_batches_produced_at
  ON public.production_batches (produced_at DESC);

CREATE INDEX IF NOT EXISTS idx_stock_receipts_received_at
  ON public.stock_receipts (received_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at
  ON public.audit_logs (created_at DESC);

-- ---------------------------------------------------------------------------
-- 2. Sales report (issued value, time series, department/category/product)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_sales(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_granularity TEXT,
  p_department TEXT,
  p_category_id UUID,
  p_product_id UUID,
  p_waiter_id UUID,
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_granularity IS NULL OR p_granularity NOT IN ('day', 'week', 'month') THEN
    RAISE EXCEPTION 'Invalid report granularity.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  WITH filtered AS MATERIALIZED (
    SELECT
      fi.id AS issue_id,
      fi.created_at,
      fi.department,
      fi.waiter_id,
      fi.issued_by,
      fii.id AS issue_line_id,
      fii.product_id,
      fii.product_name_snapshot,
      oi.category_name_snapshot,
      fii.quantity_issued,
      fii.line_total
    FROM public.fulfillment_issue_items fii
    JOIN public.fulfillment_issues fi ON fi.id = fii.issue_id
    JOIN public.order_items oi ON oi.id = fii.order_item_id
    WHERE fi.created_at >= p_from
      AND fi.created_at < p_to
      AND (p_department IS NULL OR fi.department = p_department)
      AND (p_product_id IS NULL OR fii.product_id = p_product_id)
      AND (p_waiter_id IS NULL OR fi.waiter_id = p_waiter_id)
      AND (p_employee_id IS NULL OR fi.issued_by = p_employee_id)
      AND (
        p_category_id IS NULL
        OR EXISTS (
          SELECT 1
            FROM public.categories c
           WHERE c.id = p_category_id
             AND lower(btrim(c.name)) = lower(btrim(oi.category_name_snapshot))
        )
      )
  ),
  bounds AS (
    SELECT
      (p_from AT TIME ZONE 'Africa/Addis_Ababa') AS local_from,
      (p_to AT TIME ZONE 'Africa/Addis_Ababa') AS local_to
  ),
  buckets AS (
    SELECT gs::date AS bucket_date
    FROM bounds b
    CROSS JOIN LATERAL generate_series(
      CASE p_granularity
        WHEN 'month' THEN date_trunc('month', b.local_from)
        WHEN 'week' THEN date_trunc('week', b.local_from)
        ELSE date_trunc('day', b.local_from)
      END,
      CASE p_granularity
        WHEN 'month' THEN date_trunc('month', b.local_to - interval '1 microsecond')
        WHEN 'week' THEN date_trunc('week', b.local_to - interval '1 microsecond')
        ELSE date_trunc('day', b.local_to - interval '1 microsecond')
      END,
      CASE p_granularity
        WHEN 'month' THEN interval '1 month'
        WHEN 'week' THEN interval '1 week'
        ELSE interval '1 day'
      END
    ) AS gs
  ),
  grouped AS (
    SELECT
      date_trunc(p_granularity, f.created_at AT TIME ZONE 'Africa/Addis_Ababa')::date AS bucket_date,
      SUM(f.line_total) AS sales,
      SUM(CASE WHEN f.department = 'bakery' THEN f.line_total ELSE 0 END) AS bakery_sales,
      SUM(CASE WHEN f.department = 'drinks' THEN f.line_total ELSE 0 END) AS drinks_sales,
      SUM(f.quantity_issued) AS quantity_issued
    FROM filtered f
    GROUP BY 1
  ),
  series AS (
    SELECT
      to_char(b.bucket_date, 'YYYY-MM-DD') AS bucket,
      ROUND(COALESCE(g.sales, 0), 2) AS sales,
      ROUND(COALESCE(g.bakery_sales, 0), 2) AS bakery_sales,
      ROUND(COALESCE(g.drinks_sales, 0), 2) AS drinks_sales,
      ROUND(COALESCE(g.quantity_issued, 0), 3) AS quantity_issued
    FROM buckets b
    LEFT JOIN grouped g ON g.bucket_date = b.bucket_date
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalSales', ROUND(COALESCE(SUM(line_total), 0), 2),
        'bakerySales', ROUND(COALESCE(SUM(line_total) FILTER (WHERE department = 'bakery'), 0), 2),
        'drinksSales', ROUND(COALESCE(SUM(line_total) FILTER (WHERE department = 'drinks'), 0), 2),
        'totalQuantityIssued', ROUND(COALESCE(SUM(quantity_issued), 0), 3),
        'issueCount', COUNT(DISTINCT issue_id),
        'lineCount', COUNT(*)
      )
      FROM filtered
    ),
    'series', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'bucket', bucket,
            'sales', sales,
            'bakerySales', bakery_sales,
            'drinksSales', drinks_sales,
            'quantityIssued', quantity_issued
          )
          ORDER BY bucket
        )
        FROM series
      ),
      '[]'::jsonb
    ),
    'departments', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'department', department,
            'sales', ROUND(sales, 2),
            'quantityIssued', ROUND(quantity_issued, 3),
            'issueCount', issue_count
          )
          ORDER BY department
        )
        FROM (
          SELECT
            department,
            SUM(line_total) AS sales,
            SUM(quantity_issued) AS quantity_issued,
            COUNT(DISTINCT issue_id)::int AS issue_count
          FROM filtered
          GROUP BY department
        ) d
      ),
      '[]'::jsonb
    ),
    'categories', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'categoryName', category_name,
            'sales', ROUND(sales, 2),
            'quantityIssued', ROUND(quantity_issued, 3),
            'issueCount', issue_count
          )
          ORDER BY sales DESC, category_name
        )
        FROM (
          SELECT
            category_name_snapshot AS category_name,
            SUM(line_total) AS sales,
            SUM(quantity_issued) AS quantity_issued,
            COUNT(DISTINCT issue_id)::int AS issue_count
          FROM filtered
          GROUP BY category_name_snapshot
        ) c
      ),
      '[]'::jsonb
    ),
    'products', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'productId', product_id,
            'productName', product_name,
            'categoryName', category_name,
            'department', department,
            'sales', ROUND(sales, 2),
            'quantityIssued', ROUND(quantity_issued, 3),
            'issueCount', issue_count
          )
          ORDER BY sales DESC, product_name, product_id
        )
        FROM (
          SELECT
            product_id,
            (ARRAY_AGG(product_name_snapshot ORDER BY created_at DESC, issue_line_id DESC))[1] AS product_name,
            (ARRAY_AGG(category_name_snapshot ORDER BY created_at DESC, issue_line_id DESC))[1] AS category_name,
            (ARRAY_AGG(department ORDER BY created_at DESC, issue_line_id DESC))[1] AS department,
            SUM(line_total) AS sales,
            SUM(quantity_issued) AS quantity_issued,
            COUNT(DISTINCT issue_id)::int AS issue_count
          FROM filtered
          GROUP BY product_id
          ORDER BY SUM(line_total) DESC, product_name, product_id
          LIMIT 20
        ) p
      ),
      '[]'::jsonb
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Orders report (counts, status distribution, departments, waiters, rows)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_orders(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_status TEXT,
  p_department TEXT,
  p_waiter_id UUID,
  p_employee_id UUID,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_status IS NOT NULL AND p_status NOT IN ('open', 'in_progress', 'ready', 'collected', 'served', 'cancelled') THEN
    RAISE EXCEPTION 'Invalid order status filter.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      o.id,
      o.order_number,
      o.waiter_id,
      u.full_name AS waiter_name,
      o.table_reference,
      o.notes,
      o.status,
      o.total_amount,
      o.created_at,
      o.updated_at,
      o.collected_at,
      o.served_at,
      o.cancelled_at,
      COALESCE(
        (
          SELECT SUM(fi.total_amount)
            FROM public.fulfillment_issues fi
           WHERE fi.order_id = o.id
        ),
        0
      )::numeric AS issued_amount
    FROM public.orders o
    JOIN public.users u ON u.id = o.waiter_id
    WHERE o.created_at >= p_from
      AND o.created_at < p_to
      AND (p_status IS NULL OR o.status = p_status)
      AND (p_waiter_id IS NULL OR o.waiter_id = p_waiter_id)
      AND (
        p_department IS NULL
        OR EXISTS (
          SELECT 1
            FROM public.order_fulfillments f
           WHERE f.order_id = o.id
             AND f.department = p_department
        )
      )
      AND (
        p_employee_id IS NULL
        OR EXISTS (
          SELECT 1
            FROM public.order_fulfillments f
            LEFT JOIN public.fulfillment_issues fi ON fi.fulfillment_id = f.id
           WHERE f.order_id = o.id
             AND (f.handled_by = p_employee_id OR fi.issued_by = p_employee_id)
        )
      )
      AND (
        v_search IS NULL
        OR o.order_number ILIKE '%' || v_search || '%'
        OR COALESCE(o.table_reference, '') ILIKE '%' || v_search || '%'
        OR u.full_name ILIKE '%' || v_search || '%'
        OR COALESCE(o.notes, '') ILIKE '%' || v_search || '%'
      )
  ),
  status_list(status) AS (
    VALUES ('open'), ('in_progress'), ('ready'), ('collected'), ('served'), ('cancelled')
  ),
  status_agg AS (
    SELECT
      status,
      COUNT(*)::int AS order_count,
      ROUND(COALESCE(SUM(total_amount), 0), 2) AS ordered_value
    FROM base
    GROUP BY status
  ),
  counts AS (
    SELECT
      COUNT(*)::int AS total_orders,
      COUNT(*) FILTER (WHERE status = 'served')::int AS completed_orders,
      COUNT(*) FILTER (WHERE status = 'collected')::int AS collected_orders,
      COUNT(*) FILTER (WHERE status IN ('collected', 'served'))::int AS fulfilled_orders,
      COUNT(*) FILTER (WHERE status IN ('open', 'in_progress', 'ready'))::int AS pending_orders,
      COUNT(*) FILTER (WHERE status = 'cancelled')::int AS cancelled_orders,
      ROUND(COALESCE(SUM(total_amount) FILTER (WHERE status <> 'cancelled'), 0), 2) AS ordered_value,
      ROUND(COALESCE(SUM(total_amount) FILTER (WHERE status = 'cancelled'), 0), 2) AS cancelled_value,
      ROUND(COALESCE(SUM(issued_amount), 0), 2) AS issued_value
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalOrders', total_orders,
        'completedOrders', completed_orders,
        'collectedOrders', collected_orders,
        'fulfilledOrders', fulfilled_orders,
        'pendingOrders', pending_orders,
        'cancelledOrders', cancelled_orders,
        'orderedValue', ordered_value,
        'cancelledOrderValue', cancelled_value,
        'issuedValue', issued_value,
        'completionRate', CASE
          WHEN total_orders - cancelled_orders > 0
            THEN ROUND(completed_orders::numeric / (total_orders - cancelled_orders), 4)
          ELSE 0
        END
      )
      FROM counts
    ),
    'statusDistribution', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'status', sl.status,
            'orderCount', COALESCE(sa.order_count, 0),
            'orderedValue', COALESCE(sa.ordered_value, 0)
          )
          ORDER BY sl.status
        )
        FROM status_list sl
        LEFT JOIN status_agg sa ON sa.status = sl.status
      ),
      '[]'::jsonb
    ),
    'departments', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'department', x.department,
            'orderCount', x.order_count,
            'orderedValue', ROUND(x.ordered_value, 2),
            'quantityOrdered', ROUND(x.quantity_ordered, 3)
          )
          ORDER BY x.department
        )
        FROM (
          SELECT
            oi.department_snapshot AS department,
            COUNT(DISTINCT b.id)::int AS order_count,
            COALESCE(SUM(oi.line_total), 0) AS ordered_value,
            COALESCE(SUM(oi.quantity), 0) AS quantity_ordered
          FROM base b
          JOIN public.order_items oi ON oi.order_id = b.id
          WHERE b.status <> 'cancelled'
          GROUP BY oi.department_snapshot
        ) x
      ),
      '[]'::jsonb
    ),
    'waiters', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'waiterId', waiter_id,
            'waiterName', waiter_name,
            'orderCount', order_count,
            'completedOrders', completed_count,
            'pendingOrders', pending_count,
            'cancelledOrders', cancelled_count,
            'orderedValue', ordered_value
          )
          ORDER BY ordered_value DESC, waiter_name, waiter_id
        )
        FROM (
          SELECT
            waiter_id,
            waiter_name,
            COUNT(*)::int AS order_count,
            COUNT(*) FILTER (WHERE status = 'served')::int AS completed_count,
            COUNT(*) FILTER (WHERE status IN ('open', 'in_progress', 'ready'))::int AS pending_count,
            COUNT(*) FILTER (WHERE status = 'cancelled')::int AS cancelled_count,
            ROUND(COALESCE(SUM(total_amount) FILTER (WHERE status <> 'cancelled'), 0), 2) AS ordered_value
          FROM base
          GROUP BY waiter_id, waiter_name
        ) w
      ),
      '[]'::jsonb
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'orderNumber', r.order_number,
            'waiterId', r.waiter_id,
            'waiterName', r.waiter_name,
            'tableReference', r.table_reference,
            'notes', r.notes,
            'status', r.status,
            'totalAmount', ROUND(r.total_amount, 2),
            'issuedAmount', ROUND(r.issued_amount, 2),
            'currency', 'ETB',
            'createdAt', r.created_at,
            'updatedAt', r.updated_at,
            'collectedAt', r.collected_at,
            'servedAt', r.served_at,
            'cancelledAt', r.cancelled_at,
            'fulfillments', COALESCE(r.fulfillments, '[]'::jsonb)
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            (
              SELECT jsonb_agg(
                jsonb_build_object(
                  'department', f.department,
                  'status', f.status,
                  'handledById', f.handled_by,
                  'issuedAt', f.issued_at
                )
                ORDER BY f.department
              )
              FROM public.order_fulfillments f
              WHERE f.order_id = b.id
            ) AS fulfillments,
            ROW_NUMBER() OVER (ORDER BY b.created_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.created_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_orders FROM counts),
      'totalPages', CASE
        WHEN (SELECT total_orders FROM counts) = 0 THEN 0
        ELSE CEIL((SELECT total_orders FROM counts)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Product performance report
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_products(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_department TEXT,
  p_category_id UUID,
  p_product_id UUID,
  p_waiter_id UUID,
  p_employee_id UUID,
  p_search TEXT,
  p_sort TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_sort TEXT := COALESCE(NULLIF(btrim(p_sort), ''), 'sales_desc');
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  IF v_sort NOT IN ('sales_desc', 'sales_asc', 'quantity_desc', 'quantity_asc') THEN
    RAISE EXCEPTION 'Invalid product sort option.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH issued AS MATERIALIZED (
    SELECT
      fii.product_id,
      SUM(fii.line_total) AS sales,
      SUM(fii.quantity_issued) AS quantity_issued,
      COUNT(DISTINCT fi.id)::int AS issue_count,
      COUNT(DISTINCT fi.order_id)::int AS order_count,
      MAX(fi.created_at) AS last_issued_at,
      (ARRAY_AGG(fii.product_name_snapshot ORDER BY fi.created_at DESC, fii.id DESC))[1] AS latest_product_name,
      (ARRAY_AGG(oi.category_name_snapshot ORDER BY fi.created_at DESC, fii.id DESC))[1] AS latest_category_name,
      (ARRAY_AGG(fi.department ORDER BY fi.created_at DESC, fii.id DESC))[1] AS latest_department
    FROM public.fulfillment_issue_items fii
    JOIN public.fulfillment_issues fi ON fi.id = fii.issue_id
    JOIN public.order_items oi ON oi.id = fii.order_item_id
    WHERE fi.created_at >= p_from
      AND fi.created_at < p_to
      AND (p_department IS NULL OR fi.department = p_department)
      AND (p_product_id IS NULL OR fii.product_id = p_product_id)
      AND (p_waiter_id IS NULL OR fi.waiter_id = p_waiter_id)
      AND (p_employee_id IS NULL OR fi.issued_by = p_employee_id)
      AND (
        p_category_id IS NULL
        OR EXISTS (
          SELECT 1
            FROM public.categories c
           WHERE c.id = p_category_id
             AND lower(btrim(c.name)) = lower(btrim(oi.category_name_snapshot))
        )
      )
    GROUP BY fii.product_id
  ),
  catalog AS MATERIALIZED (
    SELECT
      p.id AS product_id,
      p.name AS current_name,
      p.is_active,
      p.is_available,
      c.id AS current_category_id,
      c.name AS current_category_name,
      c.department AS current_department,
      COALESCE(i.latest_product_name, p.name) AS product_name,
      COALESCE(i.latest_category_name, c.name) AS category_name,
      COALESCE(i.latest_department, c.department) AS department,
      ROUND(COALESCE(i.sales, 0), 2) AS sales,
      ROUND(COALESCE(i.quantity_issued, 0), 3) AS quantity_issued,
      COALESCE(i.issue_count, 0)::int AS issue_count,
      COALESCE(i.order_count, 0)::int AS order_count,
      i.last_issued_at
    FROM public.products p
    JOIN public.categories c ON c.id = p.category_id
    LEFT JOIN issued i ON i.product_id = p.id
  ),
  filtered AS MATERIALIZED (
    SELECT
      c.*,
      ROW_NUMBER() OVER (
        ORDER BY
          CASE WHEN v_sort = 'sales_desc' THEN c.sales END DESC NULLS LAST,
          CASE WHEN v_sort = 'sales_asc' THEN c.sales END ASC NULLS LAST,
          CASE WHEN v_sort = 'quantity_desc' THEN c.quantity_issued END DESC NULLS LAST,
          CASE WHEN v_sort = 'quantity_asc' THEN c.quantity_issued END ASC NULLS LAST,
          c.product_name,
          c.product_id
      ) AS rn
    FROM catalog c
    WHERE (p_product_id IS NULL OR c.product_id = p_product_id)
      AND (p_department IS NULL OR c.department = p_department)
      AND (
        p_category_id IS NULL
        OR EXISTS (
          SELECT 1
            FROM public.categories cat
           WHERE cat.id = p_category_id
             AND lower(btrim(cat.name)) = lower(btrim(c.category_name))
        )
      )
      AND (
        v_search IS NULL
        OR c.product_name ILIKE '%' || v_search || '%'
        OR c.current_name ILIKE '%' || v_search || '%'
      )
  ),
  counted AS (
    SELECT COUNT(*)::int AS total_products FROM filtered
  )
  SELECT jsonb_build_object(
    'summary', jsonb_build_object(
      'totalProducts', (SELECT total_products FROM counted),
      'productsWithSales', (SELECT COUNT(*)::int FROM filtered WHERE issue_count > 0),
      'totalSales', (SELECT ROUND(COALESCE(SUM(sales), 0), 2) FROM filtered),
      'totalQuantityIssued', (SELECT ROUND(COALESCE(SUM(quantity_issued), 0), 3) FROM filtered)
    ),
    'categories', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'categoryName', x.category_name,
            'sales', ROUND(x.sales, 2),
            'quantityIssued', ROUND(x.quantity_issued, 3),
            'issueCount', x.issue_count
          )
          ORDER BY x.sales DESC, x.category_name
        )
        FROM (
          SELECT
            oi.category_name_snapshot AS category_name,
            SUM(fii.line_total) AS sales,
            SUM(fii.quantity_issued) AS quantity_issued,
            COUNT(DISTINCT fi.id)::int AS issue_count
          FROM public.fulfillment_issue_items fii
          JOIN public.fulfillment_issues fi ON fi.id = fii.issue_id
          JOIN public.order_items oi ON oi.id = fii.order_item_id
          WHERE fi.created_at >= p_from
            AND fi.created_at < p_to
            AND (p_department IS NULL OR fi.department = p_department)
            AND (p_waiter_id IS NULL OR fi.waiter_id = p_waiter_id)
            AND (p_employee_id IS NULL OR fi.issued_by = p_employee_id)
            AND (p_product_id IS NULL OR fii.product_id = p_product_id)
            AND (
              p_category_id IS NULL
              OR EXISTS (
                SELECT 1
                  FROM public.categories c
                 WHERE c.id = p_category_id
                   AND lower(btrim(c.name)) = lower(btrim(oi.category_name_snapshot))
              )
            )
          GROUP BY oi.category_name_snapshot
        ) x
      ),
      '[]'::jsonb
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'productId', p.product_id,
            'productName', p.product_name,
            'currentProductName', p.current_name,
            'categoryId', p.current_category_id,
            'categoryName', p.category_name,
            'currentCategoryName', p.current_category_name,
            'department', p.department,
            'sales', p.sales,
            'quantityIssued', p.quantity_issued,
            'issueCount', p.issue_count,
            'orderCount', p.order_count,
            'lastIssuedAt', p.last_issued_at,
            'isActive', p.is_active,
            'isAvailable', p.is_available
          )
          ORDER BY p.rn
        )
        FROM (
          SELECT *
            FROM filtered
           ORDER BY rn
           LIMIT v_size OFFSET (v_page - 1) * v_size
        ) p
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_products FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_products FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_products FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Waiter accounts report (current balances + period activity)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_waiters(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_department TEXT,
  p_search TEXT,
  p_include_inactive BOOLEAN,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_include BOOLEAN := COALESCE(p_include_inactive, true);
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      wab.waiter_id,
      wab.waiter_name,
      wab.is_active,
      wab.total_debits_etb,
      wab.total_credits_etb,
      wab.outstanding_balance_etb,
      wab.bakery_debits_etb,
      wab.bakery_credits_etb,
      wab.bakery_outstanding_etb,
      wab.drinks_debits_etb,
      wab.drinks_credits_etb,
      wab.drinks_outstanding_etb,
      wab.last_entry_at,
      wab.entry_count,
      ROUND(COALESCE(pe.period_debits, 0), 2) AS period_debits,
      ROUND(COALESCE(pe.period_credits, 0), 2) AS period_credits,
      ROUND(COALESCE(pe.period_payments_received, 0), 2) AS period_payments_received,
      COALESCE(pe.period_entry_count, 0)::int AS period_entry_count
    FROM public.waiter_account_balances wab
    LEFT JOIN (
      SELECT
        e.waiter_id,
        SUM(e.amount) FILTER (WHERE e.direction = 'debit') AS period_debits,
        SUM(e.amount) FILTER (WHERE e.direction = 'credit') AS period_credits,
        SUM(e.amount) FILTER (WHERE e.direction = 'credit' AND e.entry_type = 'credit_settlement') AS period_payments_received,
        COUNT(*)::int AS period_entry_count
      FROM public.waiter_ledger_entries e
      WHERE e.created_at >= p_from
        AND e.created_at < p_to
        AND (p_department IS NULL OR e.department = p_department)
      GROUP BY e.waiter_id
    ) pe ON pe.waiter_id = wab.waiter_id
    WHERE (v_include OR wab.is_active)
      AND (v_search IS NULL OR wab.waiter_name ILIKE '%' || v_search || '%')
  ),
  selected AS MATERIALIZED (
    SELECT
      b.*,
      CASE p_department
        WHEN 'bakery' THEN b.bakery_outstanding_etb
        WHEN 'drinks' THEN b.drinks_outstanding_etb
        ELSE b.outstanding_balance_etb
      END AS selected_outstanding,
      CASE p_department
        WHEN 'bakery' THEN b.bakery_debits_etb
        WHEN 'drinks' THEN b.drinks_debits_etb
        ELSE b.total_debits_etb
      END AS selected_debits,
      CASE p_department
        WHEN 'bakery' THEN b.bakery_credits_etb
        WHEN 'drinks' THEN b.drinks_credits_etb
        ELSE b.total_credits_etb
      END AS selected_credits
    FROM base b
  ),
  counted AS (
    SELECT COUNT(*)::int AS total_waiters FROM selected
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalWaiters', COUNT(*)::int,
        'activeWaiters', COUNT(*) FILTER (WHERE is_active)::int,
        'outstandingWaiters', COUNT(*) FILTER (WHERE selected_outstanding > 0)::int,
        'totalDebits', ROUND(COALESCE(SUM(selected_debits), 0), 2),
        'totalCredits', ROUND(COALESCE(SUM(selected_credits), 0), 2),
        'totalOutstanding', ROUND(COALESCE(SUM(selected_outstanding), 0), 2),
        'totalBakeryOutstanding', ROUND(COALESCE(SUM(bakery_outstanding_etb), 0), 2),
        'totalDrinksOutstanding', ROUND(COALESCE(SUM(drinks_outstanding_etb), 0), 2),
        'periodDebits', ROUND(COALESCE(SUM(period_debits), 0), 2),
        'periodCredits', ROUND(COALESCE(SUM(period_credits), 0), 2),
        'paymentsReceived', ROUND(COALESCE(SUM(period_payments_received), 0), 2)
      )
      FROM selected
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'waiterId', r.waiter_id,
            'waiterName', r.waiter_name,
            'isActive', r.is_active,
            'outstandingBalance', ROUND(r.selected_outstanding, 2),
            'totalDebits', ROUND(r.selected_debits, 2),
            'totalCredits', ROUND(r.selected_credits, 2),
            'overallOutstandingBalance', ROUND(r.outstanding_balance_etb, 2),
            'bakeryDebits', ROUND(r.bakery_debits_etb, 2),
            'bakeryCredits', ROUND(r.bakery_credits_etb, 2),
            'bakeryOutstanding', ROUND(r.bakery_outstanding_etb, 2),
            'drinksDebits', ROUND(r.drinks_debits_etb, 2),
            'drinksCredits', ROUND(r.drinks_credits_etb, 2),
            'drinksOutstanding', ROUND(r.drinks_outstanding_etb, 2),
            'entryCount', r.entry_count,
            'lastEntryAt', r.last_entry_at,
            'periodDebits', r.period_debits,
            'periodCredits', r.period_credits,
            'paymentsReceived', r.period_payments_received,
            'periodEntryCount', r.period_entry_count
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            s.*,
            ROW_NUMBER() OVER (
              ORDER BY s.selected_outstanding DESC, s.waiter_name, s.waiter_id
            ) AS rn
          FROM selected s
          ORDER BY s.selected_outstanding DESC, s.waiter_name, s.waiter_id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_waiters FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_waiters FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_waiters FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Waiter transaction history report
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_waiter_transactions(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_waiter_id UUID,
  p_department TEXT,
  p_entry_type TEXT,
  p_employee_id UUID,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  IF p_entry_type IS NOT NULL
     AND p_entry_type NOT IN ('debit_issuance', 'credit_settlement', 'adjustment_debit', 'adjustment_credit', 'reversal') THEN
    RAISE EXCEPTION 'Invalid ledger entry type filter.' USING ERRCODE = '22023';
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      e.id,
      e.waiter_id,
      w.full_name AS waiter_name,
      e.entry_type,
      e.direction,
      e.amount,
      e.currency,
      e.department,
      e.order_id,
      o.order_number,
      e.fulfillment_id,
      e.issue_id,
      e.related_entry_id,
      e.reference_note,
      e.source_type,
      e.source_reference,
      e.recorded_by,
      rec.full_name AS recorded_by_name,
      e.created_at
    FROM public.waiter_ledger_entries e
    JOIN public.users w ON w.id = e.waiter_id
    JOIN public.users rec ON rec.id = e.recorded_by
    LEFT JOIN public.orders o ON o.id = e.order_id
    WHERE e.created_at >= p_from
      AND e.created_at < p_to
      AND (p_waiter_id IS NULL OR e.waiter_id = p_waiter_id)
      AND (p_department IS NULL OR e.department = p_department)
      AND (p_entry_type IS NULL OR e.entry_type = p_entry_type)
      AND (p_employee_id IS NULL OR e.recorded_by = p_employee_id)
  ),
  counted AS (
    SELECT
      COUNT(*)::int AS total_entries,
      ROUND(COALESCE(SUM(amount) FILTER (WHERE direction = 'debit'), 0), 2) AS total_debits,
      ROUND(COALESCE(SUM(amount) FILTER (WHERE direction = 'credit'), 0), 2) AS total_credits,
      ROUND(COALESCE(SUM(amount) FILTER (WHERE direction = 'credit' AND entry_type = 'credit_settlement'), 0), 2) AS payments_received
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalEntries', total_entries,
        'totalDebits', total_debits,
        'totalCredits', total_credits,
        'netChange', ROUND(total_debits - total_credits, 2),
        'paymentsReceived', payments_received
      )
      FROM counted
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'waiterId', r.waiter_id,
            'waiterName', r.waiter_name,
            'entryType', r.entry_type,
            'direction', r.direction,
            'amount', ROUND(r.amount, 2),
            'currency', r.currency,
            'department', r.department,
            'orderId', r.order_id,
            'orderNumber', r.order_number,
            'fulfillmentId', r.fulfillment_id,
            'issueId', r.issue_id,
            'relatedEntryId', r.related_entry_id,
            'referenceNote', r.reference_note,
            'sourceType', r.source_type,
            'sourceReference', r.source_reference,
            'recordedById', r.recorded_by,
            'recordedByName', r.recorded_by_name,
            'createdAt', r.created_at
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            ROW_NUMBER() OVER (ORDER BY b.created_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.created_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_entries FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_entries FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_entries FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Inventory levels (current snapshot)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_inventory_levels(
  p_department TEXT,
  p_item_type TEXT,
  p_stock_status TEXT,
  p_category_id UUID,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_status TEXT := COALESCE(NULLIF(btrim(p_stock_status), ''), 'all');
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  IF p_item_type IS NOT NULL AND p_item_type NOT IN ('ingredient', 'product') THEN
    RAISE EXCEPTION 'Invalid inventory item type filter.' USING ERRCODE = '22023';
  END IF;

  IF v_status NOT IN ('all', 'low', 'out') THEN
    RAISE EXCEPTION 'Invalid stock status filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH items AS MATERIALIZED (
    SELECT
      'ingredient'::text AS item_type,
      i.id AS item_id,
      i.name,
      i.department_scope AS department_scope,
      NULL::text AS department,
      i.category_id AS category_id,
      ic.name AS category_name,
      i.unit_of_measure,
      COALESCE(s.quantity_on_hand, 0) AS quantity_on_hand,
      i.low_stock_threshold,
      (i.low_stock_threshold > 0 AND COALESCE(s.quantity_on_hand, 0) <= i.low_stock_threshold) AS is_low_stock,
      (COALESCE(s.quantity_on_hand, 0) = 0) AS is_out_of_stock,
      ROUND(COALESCE(i.average_unit_cost_etb, i.latest_unit_cost_etb), 4) AS unit_cost_etb,
      CASE
        WHEN i.average_unit_cost_etb IS NOT NULL THEN 'average'
        WHEN i.latest_unit_cost_etb IS NOT NULL THEN 'latest'
        ELSE 'none'
      END AS cost_source,
      CASE
        WHEN COALESCE(i.average_unit_cost_etb, i.latest_unit_cost_etb) IS NULL THEN NULL
        ELSE ROUND(COALESCE(s.quantity_on_hand, 0) * COALESCE(i.average_unit_cost_etb, i.latest_unit_cost_etb), 2)
      END AS valuation_etb
    FROM public.ingredients i
    LEFT JOIN public.ingredient_stock s ON s.ingredient_id = i.id
    LEFT JOIN public.inventory_categories ic ON ic.id = i.category_id
    WHERE i.is_active = true
      AND (p_department IS NULL OR i.department_scope IN (p_department, 'shared'))
      AND (p_item_type IS NULL OR p_item_type = 'ingredient')
      AND (p_category_id IS NULL OR i.category_id = p_category_id)
      AND (v_search IS NULL OR i.name ILIKE '%' || v_search || '%')

    UNION ALL

    SELECT
      'product'::text AS item_type,
      p.id AS item_id,
      p.name,
      NULL::text AS department_scope,
      c.department AS department,
      p.category_id AS category_id,
      c.name AS category_name,
      p.unit_of_measure,
      COALESCE(ps.quantity_on_hand, 0) AS quantity_on_hand,
      p.low_stock_threshold,
      (p.low_stock_threshold > 0 AND COALESCE(ps.quantity_on_hand, 0) <= p.low_stock_threshold) AS is_low_stock,
      (COALESCE(ps.quantity_on_hand, 0) = 0) AS is_out_of_stock,
      NULL::numeric AS unit_cost_etb,
      'none'::text AS cost_source,
      NULL::numeric AS valuation_etb
    FROM public.products p
    JOIN public.categories c ON c.id = p.category_id
    LEFT JOIN public.product_stock ps ON ps.product_id = p.id
    WHERE p.is_active = true
      AND p.track_finished_stock = true
      AND (p_department IS NULL OR c.department = p_department)
      AND (p_item_type IS NULL OR p_item_type = 'product')
      AND (p_category_id IS NULL OR p.category_id = p_category_id)
      AND (v_search IS NULL OR p.name ILIKE '%' || v_search || '%')
  ),
  filtered AS MATERIALIZED (
    SELECT
      i.*,
      ROW_NUMBER() OVER (
        ORDER BY i.item_type, i.name, i.item_id
      ) AS rn
    FROM items i
    WHERE (v_status = 'all')
       OR (v_status = 'low' AND i.is_low_stock)
       OR (v_status = 'out' AND i.is_out_of_stock)
  ),
  counted AS (
    SELECT COUNT(*)::int AS total_items FROM filtered
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalItems', COUNT(*)::int,
        'ingredientCount', COUNT(*) FILTER (WHERE item_type = 'ingredient')::int,
        'productCount', COUNT(*) FILTER (WHERE item_type = 'product')::int,
        'lowStockCount', COUNT(*) FILTER (WHERE is_low_stock)::int,
        'outOfStockCount', COUNT(*) FILTER (WHERE is_out_of_stock)::int,
        'inStockCount', COUNT(*) FILTER (WHERE quantity_on_hand > 0)::int,
        'totalIngredientValueEtb', ROUND(COALESCE(SUM(valuation_etb) FILTER (WHERE item_type = 'ingredient'), 0), 2),
        'ingredientsWithoutCostCount', COUNT(*) FILTER (WHERE item_type = 'ingredient' AND cost_source = 'none')::int
      )
      FROM filtered
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'itemId', f.item_id,
            'itemType', f.item_type,
            'name', f.name,
            'departmentScope', f.department_scope,
            'department', f.department,
            'categoryId', f.category_id,
            'categoryName', f.category_name,
            'unitOfMeasure', f.unit_of_measure,
            'quantityOnHand', ROUND(f.quantity_on_hand, 3),
            'lowStockThreshold', ROUND(f.low_stock_threshold, 3),
            'isLowStock', f.is_low_stock,
            'isOutOfStock', f.is_out_of_stock,
            'unitCostEtb', f.unit_cost_etb,
            'costSource', f.cost_source,
            'valuationEtb', f.valuation_etb
          )
          ORDER BY f.rn
        )
        FROM (
          SELECT *
            FROM filtered
           ORDER BY rn
           LIMIT v_size OFFSET (v_page - 1) * v_size
        ) f
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_items FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_items FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_items FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. Inventory movements report (history, consumption, waste, adjustments)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_inventory_movements(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_department TEXT,
  p_item_type TEXT,
  p_movement_type TEXT,
  p_ingredient_id UUID,
  p_product_id UUID,
  p_employee_id UUID,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  IF p_item_type IS NOT NULL AND p_item_type NOT IN ('ingredient', 'product') THEN
    RAISE EXCEPTION 'Invalid inventory item type filter.' USING ERRCODE = '22023';
  END IF;

  IF p_movement_type IS NOT NULL
     AND p_movement_type NOT IN ('purchase_in', 'production_in', 'ingredient_consume', 'sale_issue', 'wastage', 'adjustment', 'reversal') THEN
    RAISE EXCEPTION 'Invalid stock movement type filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      sm.id,
      sm.created_at,
      sm.movement_type,
      sm.quantity_delta,
      sm.balance_after,
      sm.previous_balance,
      sm.input_quantity,
      sm.input_unit,
      sm.unit_cost_etb,
      sm.total_cost_etb,
      sm.reference_type,
      sm.reference_id,
      sm.reason,
      sm.related_movement_id,
      sm.recorded_by,
      rec.full_name AS recorded_by_name,
      sm.ingredient_id,
      sm.product_id,
      CASE WHEN sm.ingredient_id IS NOT NULL THEN 'ingredient' ELSE 'product' END AS item_type,
      COALESCE(i.name, p.name, 'Unknown item') AS item_name,
      COALESCE(sm.unit_of_measure, i.unit_of_measure, p.unit_of_measure) AS unit_of_measure,
      CASE WHEN sm.ingredient_id IS NOT NULL THEN i.department_scope ELSE c.department END AS department_scope
    FROM public.stock_movements sm
    LEFT JOIN public.ingredients i ON i.id = sm.ingredient_id
    LEFT JOIN public.products p ON p.id = sm.product_id
    LEFT JOIN public.categories c ON c.id = p.category_id
    JOIN public.users rec ON rec.id = sm.recorded_by
    WHERE sm.created_at >= p_from
      AND sm.created_at < p_to
      AND (p_movement_type IS NULL OR sm.movement_type = p_movement_type)
      AND (
        p_item_type IS NULL
        OR (p_item_type = 'ingredient' AND sm.ingredient_id IS NOT NULL)
        OR (p_item_type = 'product' AND sm.product_id IS NOT NULL)
      )
      AND (p_ingredient_id IS NULL OR sm.ingredient_id = p_ingredient_id)
      AND (p_product_id IS NULL OR sm.product_id = p_product_id)
      AND (p_employee_id IS NULL OR sm.recorded_by = p_employee_id)
      AND (
        p_department IS NULL
        OR (sm.ingredient_id IS NOT NULL AND i.department_scope IN (p_department, 'shared'))
        OR (sm.product_id IS NOT NULL AND c.department = p_department)
      )
      AND (
        v_search IS NULL
        OR COALESCE(i.name, p.name, '') ILIKE '%' || v_search || '%'
        OR COALESCE(sm.reference_type, '') ILIKE '%' || v_search || '%'
        OR COALESCE(sm.reason, '') ILIKE '%' || v_search || '%'
      )
  ),
  type_list(movement_type) AS (
    VALUES
      ('purchase_in'),
      ('production_in'),
      ('ingredient_consume'),
      ('sale_issue'),
      ('wastage'),
      ('adjustment'),
      ('reversal')
  ),
  type_agg AS (
    SELECT
      movement_type,
      COUNT(*)::int AS movement_count,
      ROUND(COALESCE(SUM(total_cost_etb), 0), 2) AS total_cost_etb
    FROM base
    GROUP BY movement_type
  ),
  counted AS (
    SELECT
      COUNT(*)::int AS total_movements,
      ROUND(COALESCE(SUM(total_cost_etb), 0), 2) AS total_cost_etb,
      COUNT(*) FILTER (WHERE total_cost_etb IS NULL)::int AS movements_without_cost
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalMovements', total_movements,
        'totalCostEtb', total_cost_etb,
        'movementsWithoutCostCount', movements_without_cost
      )
      FROM counted
    ),
    'byType', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'movementType', tl.movement_type,
            'movementCount', COALESCE(ta.movement_count, 0),
            'totalCostEtb', COALESCE(ta.total_cost_etb, 0)
          )
          ORDER BY tl.movement_type
        )
        FROM type_list tl
        LEFT JOIN type_agg ta ON ta.movement_type = tl.movement_type
      ),
      '[]'::jsonb
    ),
    'items', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'itemType', x.item_type,
            'itemId', x.item_id,
            'itemName', x.item_name,
            'unitOfMeasure', x.unit_of_measure,
            'movementCount', x.movement_count,
            'quantityIn', ROUND(x.quantity_in, 3),
            'quantityOut', ROUND(x.quantity_out, 3),
            'netQuantity', ROUND(x.net_quantity, 3),
            'totalCostEtb', ROUND(x.total_cost_etb, 2)
          )
          ORDER BY x.movement_count DESC, x.item_name, x.item_id
        )
        FROM (
          SELECT
            item_type,
            COALESCE(ingredient_id, product_id) AS item_id,
            item_name,
            unit_of_measure,
            COUNT(*)::int AS movement_count,
            COALESCE(SUM(quantity_delta) FILTER (WHERE quantity_delta > 0), 0) AS quantity_in,
            COALESCE(SUM(-quantity_delta) FILTER (WHERE quantity_delta < 0), 0) AS quantity_out,
            COALESCE(SUM(quantity_delta), 0) AS net_quantity,
            COALESCE(SUM(total_cost_etb), 0) AS total_cost_etb
          FROM base
          GROUP BY item_type, COALESCE(ingredient_id, product_id), item_name, unit_of_measure
          ORDER BY COUNT(*) DESC, item_name, COALESCE(ingredient_id, product_id)
          LIMIT 50
        ) x
      ),
      '[]'::jsonb
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'itemType', r.item_type,
            'itemId', COALESCE(r.ingredient_id, r.product_id),
            'ingredientId', r.ingredient_id,
            'productId', r.product_id,
            'itemName', r.item_name,
            'unitOfMeasure', r.unit_of_measure,
            'departmentScope', r.department_scope,
            'movementType', r.movement_type,
            'quantityDelta', ROUND(r.quantity_delta, 3),
            'balanceAfter', ROUND(r.balance_after, 3),
            'previousBalance', ROUND(r.previous_balance, 3),
            'inputQuantity', ROUND(r.input_quantity, 3),
            'inputUnit', r.input_unit,
            'unitCostEtb', r.unit_cost_etb,
            'totalCostEtb', r.total_cost_etb,
            'referenceType', r.reference_type,
            'referenceId', r.reference_id,
            'reason', r.reason,
            'recordedById', r.recorded_by,
            'recordedByName', r.recorded_by_name,
            'relatedMovementId', r.related_movement_id,
            'createdAt', r.created_at
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            ROW_NUMBER() OVER (ORDER BY b.created_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.created_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_movements FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_movements FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_movements FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 9. Inventory receipts report
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_inventory_receipts(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_department TEXT,
  p_ingredient_id UUID,
  p_employee_id UUID,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_department IS NOT NULL AND p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Invalid department filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      sr.id,
      sr.ingredient_id,
      i.name AS ingredient_name,
      i.department_scope,
      sr.quantity_received,
      sr.unit_of_measure,
      sr.base_quantity,
      sr.ingredient_unit,
      sr.supplier_name,
      sr.total_cost_etb,
      sr.unit_cost_etb,
      sr.received_at,
      sr.delivery_reference,
      sr.is_partial_delivery,
      sr.notes,
      sr.received_by,
      rec.full_name AS received_by_name,
      sr.created_at
    FROM public.stock_receipts sr
    JOIN public.ingredients i ON i.id = sr.ingredient_id
    JOIN public.users rec ON rec.id = sr.received_by
    WHERE sr.received_at >= p_from
      AND sr.received_at < p_to
      AND (p_department IS NULL OR i.department_scope IN (p_department, 'shared'))
      AND (p_ingredient_id IS NULL OR sr.ingredient_id = p_ingredient_id)
      AND (p_employee_id IS NULL OR sr.received_by = p_employee_id)
      AND (
        v_search IS NULL
        OR i.name ILIKE '%' || v_search || '%'
        OR COALESCE(sr.supplier_name, '') ILIKE '%' || v_search || '%'
        OR COALESCE(sr.delivery_reference, '') ILIKE '%' || v_search || '%'
        OR COALESCE(sr.notes, '') ILIKE '%' || v_search || '%'
      )
  ),
  counted AS (
    SELECT
      COUNT(*)::int AS total_receipts,
      ROUND(COALESCE(SUM(total_cost_etb), 0), 2) AS total_cost_etb,
      COUNT(*) FILTER (WHERE total_cost_etb IS NULL)::int AS receipts_without_cost,
      COUNT(DISTINCT ingredient_id)::int AS distinct_ingredients,
      COUNT(*) FILTER (WHERE is_partial_delivery)::int AS partial_deliveries
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalReceipts', total_receipts,
        'totalCostEtb', total_cost_etb,
        'receiptsWithoutCostCount', receipts_without_cost,
        'distinctIngredients', distinct_ingredients,
        'partialDeliveries', partial_deliveries
      )
      FROM counted
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'ingredientId', r.ingredient_id,
            'ingredientName', r.ingredient_name,
            'departmentScope', r.department_scope,
            'quantityReceived', ROUND(r.quantity_received, 3),
            'unitOfMeasure', r.unit_of_measure,
            'baseQuantity', ROUND(r.base_quantity, 3),
            'ingredientUnit', r.ingredient_unit,
            'supplierName', r.supplier_name,
            'totalCostEtb', r.total_cost_etb,
            'unitCostEtb', r.unit_cost_etb,
            'receivedAt', r.received_at,
            'deliveryReference', r.delivery_reference,
            'isPartialDelivery', r.is_partial_delivery,
            'notes', r.notes,
            'receivedById', r.received_by,
            'receivedByName', r.received_by_name,
            'createdAt', r.created_at
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            ROW_NUMBER() OVER (ORDER BY b.received_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.received_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_receipts FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_receipts FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_receipts FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 10. Bakery production report
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_production(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_product_id UUID,
  p_baker_id UUID,
  p_status TEXT,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  IF p_status IS NOT NULL AND p_status NOT IN ('draft', 'in_progress', 'completed', 'cancelled') THEN
    RAISE EXCEPTION 'Invalid production status filter.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      pb.id,
      pb.batch_code,
      pb.product_id,
      COALESCE(pb.product_name_snapshot, p.name) AS product_name,
      COALESCE(pb.product_unit_snapshot, p.unit_of_measure) AS product_unit,
      pb.baker_id,
      baker.full_name AS baker_name,
      pb.status,
      pb.planned_quantity,
      pb.actual_quantity,
      pb.wastage_quantity,
      ROUND(pb.actual_quantity - pb.wastage_quantity, 3) AS net_finished_quantity,
      pb.produced_at,
      pb.started_at,
      pb.completed_at,
      pb.completed_by,
      comp.full_name AS completed_by_name,
      pb.recipe_version_id,
      pb.notes,
      pb.created_at,
      pb.updated_at
    FROM public.production_batches pb
    JOIN public.users baker ON baker.id = pb.baker_id
    LEFT JOIN public.products p ON p.id = pb.product_id
    LEFT JOIN public.users comp ON comp.id = pb.completed_by
    WHERE pb.produced_at >= p_from
      AND pb.produced_at < p_to
      AND (p_product_id IS NULL OR pb.product_id = p_product_id)
      AND (p_baker_id IS NULL OR pb.baker_id = p_baker_id)
      AND (p_status IS NULL OR pb.status = p_status)
      AND (
        v_search IS NULL
        OR pb.batch_code ILIKE '%' || v_search || '%'
        OR COALESCE(pb.product_name_snapshot, p.name, '') ILIKE '%' || v_search || '%'
        OR baker.full_name ILIKE '%' || v_search || '%'
      )
  ),
  counted AS (
    SELECT
      COUNT(*)::int AS total_batches,
      COUNT(*) FILTER (WHERE status = 'completed')::int AS completed_batches,
      COUNT(*) FILTER (WHERE status = 'in_progress')::int AS in_progress_batches,
      COUNT(*) FILTER (WHERE status = 'draft')::int AS draft_batches,
      COUNT(*) FILTER (WHERE status = 'cancelled')::int AS cancelled_batches,
      ROUND(COALESCE(SUM(planned_quantity) FILTER (WHERE status <> 'cancelled'), 0), 3) AS planned_quantity,
      ROUND(COALESCE(SUM(actual_quantity) FILTER (WHERE status = 'completed'), 0), 3) AS actual_quantity,
      ROUND(COALESCE(SUM(wastage_quantity) FILTER (WHERE status = 'completed'), 0), 3) AS wastage_quantity,
      ROUND(COALESCE(SUM(net_finished_quantity) FILTER (WHERE status = 'completed'), 0), 3) AS net_finished_quantity
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalBatches', total_batches,
        'completedBatches', completed_batches,
        'inProgressBatches', in_progress_batches,
        'draftBatches', draft_batches,
        'cancelledBatches', cancelled_batches,
        'plannedQuantity', planned_quantity,
        'actualQuantity', actual_quantity,
        'wastageQuantity', wastage_quantity,
        'netFinishedQuantity', net_finished_quantity
      )
      FROM counted
    ),
    'products', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'productId', x.product_id,
            'productName', x.product_name,
            'batchCount', x.batch_count,
            'actualQuantity', ROUND(x.actual_quantity, 3),
            'wastageQuantity', ROUND(x.wastage_quantity, 3),
            'netFinishedQuantity', ROUND(x.net_finished_quantity, 3),
            'lastCompletedAt', x.last_completed_at
          )
          ORDER BY x.actual_quantity DESC, x.product_name, x.product_id
        )
        FROM (
          SELECT
            product_id,
            (ARRAY_AGG(product_name ORDER BY completed_at DESC NULLS LAST, created_at DESC, id DESC))[1] AS product_name,
            COUNT(*)::int AS batch_count,
            SUM(actual_quantity) AS actual_quantity,
            SUM(wastage_quantity) AS wastage_quantity,
            SUM(net_finished_quantity) AS net_finished_quantity,
            MAX(completed_at) AS last_completed_at
          FROM base
          WHERE status = 'completed'
          GROUP BY product_id
        ) x
      ),
      '[]'::jsonb
    ),
    'ingredients', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'ingredientId', x.ingredient_id,
            'ingredientName', x.ingredient_name,
            'unitOfMeasure', x.unit_of_measure,
            'quantityUsed', ROUND(x.quantity_used, 3),
            'batchCount', x.batch_count
          )
          ORDER BY x.quantity_used DESC, x.ingredient_name, x.ingredient_id
        )
        FROM (
          SELECT
            i.id AS ingredient_id,
            i.name AS ingredient_name,
            i.unit_of_measure,
            SUM(pc.quantity_used) AS quantity_used,
            COUNT(DISTINCT pc.batch_id)::int AS batch_count
          FROM base b
          JOIN public.production_consumptions pc ON pc.batch_id = b.id
          JOIN public.ingredients i ON i.id = pc.ingredient_id
          WHERE b.status = 'completed'
          GROUP BY i.id, i.name, i.unit_of_measure
        ) x
      ),
      '[]'::jsonb
    ),
    'availability', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'productId', p.id,
            'productName', p.name,
            'categoryName', c.name,
            'unitOfMeasure', p.unit_of_measure,
            'quantityOnHand', ROUND(COALESCE(ps.quantity_on_hand, 0), 3),
            'lowStockThreshold', ROUND(p.low_stock_threshold, 3),
            'isLowStock', (p.low_stock_threshold > 0 AND COALESCE(ps.quantity_on_hand, 0) <= p.low_stock_threshold),
            'isOutOfStock', (COALESCE(ps.quantity_on_hand, 0) = 0)
          )
          ORDER BY p.name, p.id
        )
        FROM public.products p
        JOIN public.categories c ON c.id = p.category_id
        LEFT JOIN public.product_stock ps ON ps.product_id = p.id
        WHERE p.is_active = true
          AND p.track_finished_stock = true
          AND c.department = 'bakery'
          AND (p_product_id IS NULL OR p.id = p_product_id)
      ),
      '[]'::jsonb
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'batchCode', r.batch_code,
            'productId', r.product_id,
            'productName', r.product_name,
            'productUnit', r.product_unit,
            'bakerId', r.baker_id,
            'bakerName', r.baker_name,
            'status', r.status,
            'plannedQuantity', ROUND(r.planned_quantity, 3),
            'actualQuantity', ROUND(r.actual_quantity, 3),
            'wastageQuantity', ROUND(r.wastage_quantity, 3),
            'netFinishedQuantity', r.net_finished_quantity,
            'producedAt', r.produced_at,
            'startedAt', r.started_at,
            'completedAt', r.completed_at,
            'completedById', r.completed_by,
            'completedByName', r.completed_by_name,
            'recipeVersionId', r.recipe_version_id,
            'notes', r.notes,
            'createdAt', r.created_at,
            'updatedAt', r.updated_at
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            ROW_NUMBER() OVER (ORDER BY b.produced_at DESC, b.created_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.produced_at DESC, b.created_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_batches FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_batches FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_batches FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 11. Employee activity report (audit logs)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.report_activity(
  p_from TIMESTAMPTZ,
  p_to TIMESTAMPTZ,
  p_actor_id UUID,
  p_action TEXT,
  p_entity_type TEXT,
  p_search TEXT,
  p_page INTEGER,
  p_page_size INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_result JSONB;
  v_search TEXT;
  v_page INTEGER := GREATEST(COALESCE(p_page, 1), 1);
  v_size INTEGER := LEAST(GREATEST(COALESCE(p_page_size, 20), 1), 5000);
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to THEN
    RAISE EXCEPTION 'Invalid report date range.' USING ERRCODE = '22023';
  END IF;

  v_search := NULLIF(btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL THEN
    v_search := replace(replace(replace(v_search, '\', '\\'), '%', '\%'), '_', '\_');
  END IF;

  WITH base AS MATERIALIZED (
    SELECT
      al.id,
      al.actor_id,
      u.full_name AS actor_name,
      al.actor_role,
      al.action,
      al.entity_type,
      al.entity_id,
      al.metadata,
      al.created_at
    FROM public.audit_logs al
    JOIN public.users u ON u.id = al.actor_id
    WHERE al.created_at >= p_from
      AND al.created_at < p_to
      AND (p_actor_id IS NULL OR al.actor_id = p_actor_id)
      AND (p_action IS NULL OR al.action = p_action)
      AND (p_entity_type IS NULL OR al.entity_type = p_entity_type)
      AND (
        v_search IS NULL
        OR al.action ILIKE '%' || v_search || '%'
        OR al.entity_type ILIKE '%' || v_search || '%'
        OR al.entity_id::text ILIKE '%' || v_search || '%'
        OR u.full_name ILIKE '%' || v_search || '%'
      )
  ),
  counted AS (
    SELECT
      COUNT(*)::int AS total_events,
      COUNT(DISTINCT actor_id)::int AS distinct_actors
    FROM base
  )
  SELECT jsonb_build_object(
    'summary', (
      SELECT jsonb_build_object(
        'totalEvents', total_events,
        'distinctActors', distinct_actors
      )
      FROM counted
    ),
    'actions', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'action', action,
            'eventCount', event_count,
            'lastEventAt', last_event_at
          )
          ORDER BY event_count DESC, action
        )
        FROM (
          SELECT action, COUNT(*)::int AS event_count, MAX(created_at) AS last_event_at
          FROM base
          GROUP BY action
        ) a
      ),
      '[]'::jsonb
    ),
    'actors', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'actorId', actor_id,
            'actorName', actor_name,
            'actorRole', actor_role,
            'eventCount', event_count,
            'lastEventAt', last_event_at
          )
          ORDER BY event_count DESC, actor_name, actor_id
        )
        FROM (
          SELECT actor_id, actor_name, actor_role, COUNT(*)::int AS event_count, MAX(created_at) AS last_event_at
          FROM base
          GROUP BY actor_id, actor_name, actor_role
          ORDER BY COUNT(*) DESC, actor_name, actor_id
          LIMIT 50
        ) a
      ),
      '[]'::jsonb
    ),
    'rows', COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'actorId', r.actor_id,
            'actorName', r.actor_name,
            'actorRole', r.actor_role,
            'action', r.action,
            'entityType', r.entity_type,
            'entityId', r.entity_id,
            'metadata', COALESCE(r.metadata, '{}'::jsonb),
            'createdAt', r.created_at
          )
          ORDER BY r.rn
        )
        FROM (
          SELECT
            b.*,
            ROW_NUMBER() OVER (ORDER BY b.created_at DESC, b.id) AS rn
          FROM base b
          ORDER BY b.created_at DESC, b.id
          LIMIT v_size OFFSET (v_page - 1) * v_size
        ) r
      ),
      '[]'::jsonb
    ),
    'pagination', jsonb_build_object(
      'page', v_page,
      'pageSize', v_size,
      'total', (SELECT total_events FROM counted),
      'totalPages', CASE
        WHEN (SELECT total_events FROM counted) = 0 THEN 0
        ELSE CEIL((SELECT total_events FROM counted)::numeric / v_size)::int
      END
    )
  )
  INTO v_result;

  RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------------------
-- 12. Privileges: service_role only (never anon/authenticated/PUBLIC)
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.report_sales(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, UUID, UUID, UUID, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_sales(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, UUID, UUID, UUID, UUID
) TO service_role;

REVOKE ALL ON FUNCTION public.report_orders(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, UUID, UUID, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_orders(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, UUID, UUID, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_products(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, UUID, UUID, UUID, UUID, TEXT, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_products(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, UUID, UUID, UUID, UUID, TEXT, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_waiters(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, BOOLEAN, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_waiters(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, BOOLEAN, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_waiter_transactions(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, TEXT, TEXT, UUID, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_waiter_transactions(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, TEXT, TEXT, UUID, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_inventory_levels(
  TEXT, TEXT, TEXT, UUID, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_inventory_levels(
  TEXT, TEXT, TEXT, UUID, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_inventory_movements(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID, UUID, UUID, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_inventory_movements(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID, UUID, UUID, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_inventory_receipts(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, UUID, UUID, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_inventory_receipts(
  TIMESTAMPTZ, TIMESTAMPTZ, TEXT, UUID, UUID, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_production(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, UUID, TEXT, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_production(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, UUID, TEXT, TEXT, INTEGER, INTEGER
) TO service_role;

REVOKE ALL ON FUNCTION public.report_activity(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, TEXT, TEXT, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_activity(
  TIMESTAMPTZ, TIMESTAMPTZ, UUID, TEXT, TEXT, TEXT, INTEGER, INTEGER
) TO service_role;


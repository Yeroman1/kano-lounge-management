-- Migration 0020: Phase 10 - Inventory RLS Policies and Function Grants

-- ---------------------------------------------------------------------------
-- 1. Inventory categories RLS
-- ---------------------------------------------------------------------------

ALTER TABLE public.inventory_categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS inventory_categories_select_by_role
  ON public.inventory_categories;

CREATE POLICY inventory_categories_select_by_role
  ON public.inventory_categories
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'baker'
      AND department_scope IN ('bakery', 'shared')
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department_scope IN ('drinks', 'shared')
    )
  );

-- ---------------------------------------------------------------------------
-- 2. Stock receipts RLS (Admin-only reads; service_role writes via RPC)
-- ---------------------------------------------------------------------------

ALTER TABLE public.stock_receipts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS stock_receipts_select_admin ON public.stock_receipts;

CREATE POLICY stock_receipts_select_admin
  ON public.stock_receipts
  FOR SELECT
  TO authenticated
  USING ((SELECT private.current_active_role()) = 'admin');

-- ---------------------------------------------------------------------------
-- 3. Low-stock alerts RLS
-- ---------------------------------------------------------------------------

ALTER TABLE public.low_stock_alerts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS low_stock_alerts_select_by_role
  ON public.low_stock_alerts;

CREATE POLICY low_stock_alerts_select_by_role
  ON public.low_stock_alerts
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'baker'
      AND (
        product_id IS NOT NULL
        OR EXISTS (
          SELECT 1
          FROM public.ingredients i
          WHERE i.id = low_stock_alerts.ingredient_id
            AND i.department_scope IN ('bakery', 'shared')
        )
      )
    )
    OR (
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND product_id IS NOT NULL
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND EXISTS (
        SELECT 1
        FROM public.ingredients i
        WHERE i.id = low_stock_alerts.ingredient_id
          AND i.department_scope IN ('drinks', 'shared')
      )
    )
  );

-- ---------------------------------------------------------------------------
-- 3b. Least-privilege table grants (consistent with Phase 5/6 write model:
--     authenticated clients are SELECT-only; all writes go through the
--     Express service-role backend and transactional RPCs).
-- ---------------------------------------------------------------------------

REVOKE ALL ON public.inventory_categories,
  public.stock_receipts,
  public.low_stock_alerts
  FROM anon;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.inventory_categories,
  public.stock_receipts,
  public.low_stock_alerts
  FROM authenticated;

GRANT SELECT ON public.inventory_categories,
  public.stock_receipts,
  public.low_stock_alerts
  TO authenticated;

GRANT ALL ON public.inventory_categories,
  public.stock_receipts,
  public.low_stock_alerts
  TO service_role;

-- ---------------------------------------------------------------------------
-- 4. Lock down privileged Phase 10 RPCs to service_role only
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.record_stock_receiving(
  UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_stock_receiving(
  UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
) TO service_role;

REVOKE ALL ON FUNCTION public.record_inventory_adjustment(
  TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_inventory_adjustment(
  TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
) TO service_role;

REVOKE ALL ON FUNCTION public.reverse_stock_movement(UUID, TEXT, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reverse_stock_movement(UUID, TEXT, TEXT, UUID)
  TO service_role;

REVOKE ALL ON FUNCTION public.sync_ingredient_low_stock_alert(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_ingredient_low_stock_alert(UUID)
  TO service_role;

REVOKE ALL ON FUNCTION public.sync_product_low_stock_alert(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_product_low_stock_alert(UUID)
  TO service_role;

REVOKE ALL ON FUNCTION public.create_recipe_version(UUID, TEXT, JSONB, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_recipe_version(UUID, TEXT, JSONB, UUID)
  TO service_role;

REVOKE ALL ON FUNCTION public.update_recipe_version(UUID, TEXT, JSONB, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_recipe_version(UUID, TEXT, JSONB, UUID)
  TO service_role;

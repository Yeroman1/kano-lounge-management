-- Migration 0012: Phase 7 - Unified customer order management
--
-- One customer order remains a single `orders` row. Line items are split into at
-- most one bakery and one drinks fulfillment. This migration adds idempotent
-- order submission, collection timestamps, per-item notes, and transactional
-- lifecycle helpers. It intentionally does not post waiter ledger debits or
-- stock movements; those belong to the later cashier issuance phase.

-- ---------------------------------------------------------------------------
-- Schema additions
-- ---------------------------------------------------------------------------

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS idempotency_key TEXT,
  ADD COLUMN IF NOT EXISTS collected_at TIMESTAMPTZ;

ALTER TABLE public.orders
  DROP CONSTRAINT IF EXISTS chk_orders_idempotency_key;
ALTER TABLE public.orders
  ADD CONSTRAINT chk_orders_idempotency_key
  CHECK (
    idempotency_key IS NULL
    OR char_length(btrim(idempotency_key)) BETWEEN 8 AND 128
  );

CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_waiter_idempotency
  ON public.orders (waiter_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_orders_waiter_status_created
  ON public.orders (waiter_id, status, created_at DESC);

ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS item_note TEXT;

ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS chk_order_items_note_length;
ALTER TABLE public.order_items
  ADD CONSTRAINT chk_order_items_note_length
  CHECK (item_note IS NULL OR char_length(item_note) <= 500);

-- ---------------------------------------------------------------------------
-- Aggregate parent order status from independent department fulfillment rows.
-- Waiter-controlled final states (collected/served/cancelled) are never
-- overwritten by this trigger.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_order_status_from_fulfillments()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_order_id UUID;
  v_active_count INTEGER;
  v_ready_count INTEGER;
  v_progress_count INTEGER;
  v_next_status TEXT;
BEGIN
  v_order_id := COALESCE(NEW.order_id, OLD.order_id);

  SELECT
    COUNT(*) FILTER (WHERE status <> 'cancelled'),
    COUNT(*) FILTER (WHERE status IN ('ready', 'issued')),
    COUNT(*) FILTER (WHERE status IN ('preparing', 'ready', 'issued'))
  INTO v_active_count, v_ready_count, v_progress_count
  FROM public.order_fulfillments
  WHERE order_id = v_order_id;

  IF v_active_count = 0 THEN
    v_next_status := 'cancelled';
  ELSIF v_ready_count = v_active_count THEN
    v_next_status := 'ready';
  ELSIF v_progress_count > 0 THEN
    v_next_status := 'in_progress';
  ELSE
    v_next_status := 'open';
  END IF;

  UPDATE public.orders
  SET status = v_next_status
  WHERE id = v_order_id
    AND status IN ('open', 'in_progress', 'ready');

  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_order_fulfillments_sync_order_status
  ON public.order_fulfillments;

CREATE TRIGGER trg_order_fulfillments_sync_order_status
  AFTER INSERT OR UPDATE OR DELETE ON public.order_fulfillments
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_order_status_from_fulfillments();

-- ---------------------------------------------------------------------------
-- Idempotent order creation with department splitting and server snapshots.
-- Only the Express service role may execute this function.
-- ---------------------------------------------------------------------------

DROP FUNCTION IF EXISTS public.create_customer_order(UUID, TEXT, TEXT, TEXT, JSONB);

CREATE OR REPLACE FUNCTION public.create_customer_order(
  p_waiter_id UUID,
  p_idempotency_key TEXT,
  p_table_reference TEXT,
  p_notes TEXT,
  p_items JSONB
)
RETURNS TABLE (created_order_id UUID, was_created BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_waiter public.users%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_department TEXT;
  v_fulfillment_id UUID;
  v_item JSONB;
  v_product_id UUID;
  v_product_name TEXT;
  v_category_name TEXT;
  v_unit_of_measure TEXT;
  v_unit_price NUMERIC;
  v_quantity NUMERIC;
  v_line_total NUMERIC;
  v_item_note TEXT;
  v_total NUMERIC(12, 2);
BEGIN
  SELECT * INTO v_waiter
  FROM public.users
  WHERE id = p_waiter_id
    AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Waiter account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_waiter.role <> 'waiter' THEN
    RAISE EXCEPTION 'Only a waiter can create a customer order.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_idempotency_key IS NULL
    OR char_length(btrim(p_idempotency_key)) < 8
    OR char_length(btrim(p_idempotency_key)) > 128 THEN
    RAISE EXCEPTION 'A valid idempotency key is required.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_items IS NULL
    OR jsonb_typeof(p_items) <> 'array'
    OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'At least one order item is required.'
      USING ERRCODE = 'P0001';
  END IF;

  -- Serialize duplicate retries for the same waiter and key.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_waiter_id::TEXT || ':' || btrim(p_idempotency_key), 0)
  );

  SELECT * INTO v_order
  FROM public.orders
  WHERE waiter_id = p_waiter_id
    AND idempotency_key = btrim(p_idempotency_key);

  IF FOUND THEN
    RETURN QUERY SELECT v_order.id, false;
    RETURN;
  END IF;

  INSERT INTO public.orders (
    waiter_id,
    table_reference,
    notes,
    status,
    idempotency_key
  )
  VALUES (
    p_waiter_id,
    NULLIF(btrim(COALESCE(p_table_reference, '')), ''),
    NULLIF(btrim(COALESCE(p_notes, '')), ''),
    'open',
    btrim(p_idempotency_key)
  )
  RETURNING * INTO v_order;

  FOR v_department IN
    SELECT DISTINCT value->>'department'
    FROM jsonb_array_elements(p_items)
    ORDER BY 1
  LOOP
    IF v_department IS NULL OR v_department NOT IN ('bakery', 'drinks') THEN
      RAISE EXCEPTION 'Order items must route to bakery or drinks.'
        USING ERRCODE = 'P0001';
    END IF;

    INSERT INTO public.order_fulfillments (order_id, department, status)
    VALUES (v_order.id, v_department, 'pending')
    RETURNING id INTO v_fulfillment_id;

    FOR v_item IN
      SELECT value
      FROM jsonb_array_elements(p_items)
      WHERE value->>'department' = v_department
    LOOP
      BEGIN
        v_product_id := (v_item->>'product_id')::UUID;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'Every order item requires a valid product id.'
          USING ERRCODE = 'P0001';
      END;

      v_product_name := btrim(COALESCE(v_item->>'product_name', ''));
      v_category_name := btrim(COALESCE(v_item->>'category_name', ''));
      v_unit_of_measure := btrim(COALESCE(v_item->>'unit_of_measure', ''));
      v_unit_price := (v_item->>'unit_price')::NUMERIC;
      v_quantity := (v_item->>'quantity')::NUMERIC;
      v_item_note := NULLIF(btrim(COALESCE(v_item->>'item_note', '')), '');

      IF v_product_id IS NULL
        OR v_product_name = ''
        OR v_category_name = ''
        OR v_unit_of_measure = '' THEN
        RAISE EXCEPTION 'Order item snapshots are incomplete.'
          USING ERRCODE = 'P0001';
      END IF;

      IF v_unit_price IS NULL
        OR v_unit_price < 0
        OR v_unit_price <> ROUND(v_unit_price, 2) THEN
        RAISE EXCEPTION 'Order item prices must be non-negative with at most 2 decimals.'
          USING ERRCODE = 'P0001';
      END IF;

      IF v_quantity IS NULL
        OR v_quantity <= 0
        OR v_quantity <> ROUND(v_quantity, 3) THEN
        RAISE EXCEPTION 'Order item quantities must be positive with at most 3 decimals.'
          USING ERRCODE = 'P0001';
      END IF;

      IF v_item_note IS NOT NULL AND char_length(v_item_note) > 500 THEN
        RAISE EXCEPTION 'Item notes must be 500 characters or fewer.'
          USING ERRCODE = 'P0001';
      END IF;

      v_line_total := ROUND(v_unit_price * v_quantity, 2);

      INSERT INTO public.order_items (
        order_id,
        fulfillment_id,
        product_id,
        product_name_snapshot,
        category_name_snapshot,
        department_snapshot,
        unit_of_measure_snapshot,
        unit_price_snapshot,
        quantity,
        line_total,
        item_status,
        item_note
      )
      VALUES (
        v_order.id,
        v_fulfillment_id,
        v_product_id,
        v_product_name,
        v_category_name,
        v_department,
        v_unit_of_measure,
        v_unit_price,
        v_quantity,
        v_line_total,
        'pending',
        v_item_note
      );
    END LOOP;
  END LOOP;

  SELECT COALESCE(SUM(line_total), 0.00)
  INTO v_total
  FROM public.order_items
  WHERE order_id = v_order.id;

  UPDATE public.orders
  SET total_amount = v_total
  WHERE id = v_order.id;

  RETURN QUERY SELECT v_order.id, true;
END;
$$;

-- ---------------------------------------------------------------------------
-- Waiter collection and serving. These helpers never post ledger or stock rows.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.collect_customer_order(
  p_order_id UUID,
  p_waiter_id UUID
)
RETURNS public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
BEGIN
  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_order.waiter_id <> p_waiter_id THEN
    RAISE EXCEPTION 'You can only update your own orders.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_order.status = 'collected' THEN
    RETURN v_order;
  END IF;

  IF v_order.status <> 'ready' THEN
    RAISE EXCEPTION 'Order must be ready before collection.'
      USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.order_fulfillments
    WHERE order_id = p_order_id
      AND status NOT IN ('ready', 'issued', 'cancelled')
  ) THEN
    RAISE EXCEPTION 'All active departments must be ready before collection.'
      USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.order_fulfillments
    WHERE order_id = p_order_id
      AND status IN ('ready', 'issued')
  ) THEN
    RAISE EXCEPTION 'Order has no collectable items.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.orders
  SET status = 'collected',
      collected_at = now()
  WHERE id = p_order_id
  RETURNING * INTO v_order;

  RETURN v_order;
END;
$$;

CREATE OR REPLACE FUNCTION public.serve_customer_order(
  p_order_id UUID,
  p_waiter_id UUID
)
RETURNS public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
BEGIN
  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_order.waiter_id <> p_waiter_id THEN
    RAISE EXCEPTION 'You can only update your own orders.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_order.status = 'served' THEN
    RETURN v_order;
  END IF;

  IF v_order.status <> 'collected' THEN
    RAISE EXCEPTION 'Order must be collected before serving.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.orders
  SET status = 'served',
      served_at = now()
  WHERE id = p_order_id
  RETURNING * INTO v_order;

  RETURN v_order;
END;
$$;

-- ---------------------------------------------------------------------------
-- Function privileges: service role only. The Flutter client must use Express.
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.create_customer_order(UUID, TEXT, TEXT, TEXT, JSONB)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.collect_customer_order(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.serve_customer_order(UUID, UUID)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_customer_order(UUID, TEXT, TEXT, TEXT, JSONB)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.collect_customer_order(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.serve_customer_order(UUID, UUID)
  TO service_role;

-- Migration 0013: Phase 7 - Department fulfillment lifecycle
--
-- Adds independently validated bakery/drinks fulfillment progress, keeps item
-- statuses aligned with their department, allows a waiter to cancel an order
-- only while every department is still pending, and enforces authoritative
-- product snapshots when an order item is inserted.
--
-- This migration deliberately does not implement cashier issuance, waiter ledger
-- debits, or stock movements. Those belong to the Phase 8 cashier workflow.

-- ---------------------------------------------------------------------------
-- Authoritative snapshot guard
--
-- Express resolves products before calling create_customer_order, but this
-- trigger guarantees that no order item can be persisted with inactive,
-- unavailable, or stale product data even if the caller is bypassed.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.validate_order_item_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_product public.products%ROWTYPE;
  v_category public.categories%ROWTYPE;
BEGIN
  SELECT * INTO v_product
  FROM public.products
  WHERE id = NEW.product_id;

  IF NOT FOUND OR v_product.is_active = false OR v_product.is_available = false THEN
    RAISE EXCEPTION 'One or more order items are no longer available.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_category
  FROM public.categories
  WHERE id = v_product.category_id;

  IF NOT FOUND OR v_category.is_active = false THEN
    RAISE EXCEPTION 'One or more order items are no longer available.'
      USING ERRCODE = 'P0001';
  END IF;

  IF NEW.department_snapshot <> v_category.department
    OR NEW.product_name_snapshot <> v_product.name
    OR NEW.category_name_snapshot <> v_category.name
    OR NEW.unit_of_measure_snapshot <> v_product.unit_of_measure
    OR NEW.unit_price_snapshot <> v_product.unit_price THEN
    RAISE EXCEPTION 'One or more order items are no longer available.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_order_items_validate_snapshot
  ON public.order_items;

CREATE TRIGGER trg_order_items_validate_snapshot
  BEFORE INSERT ON public.order_items
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_order_item_snapshot();

-- ---------------------------------------------------------------------------
-- Keep every item aligned with its department fulfillment. Items in different
-- departments still progress independently because each fulfillment has its
-- own status and trigger update.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_order_item_status_from_fulfillment()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    UPDATE public.order_items
    SET item_status = NEW.status
    WHERE fulfillment_id = NEW.id
      AND item_status <> NEW.status;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_fulfillments_sync_item_status
  ON public.order_fulfillments;

CREATE TRIGGER trg_fulfillments_sync_item_status
  AFTER UPDATE OF status ON public.order_fulfillments
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_order_item_status_from_fulfillment();

-- ---------------------------------------------------------------------------
-- Cashier-owned department progress: pending -> preparing -> ready.
-- Issuance (issued), stock deduction, and ledger debits are intentionally not
-- available in Phase 7.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.advance_department_fulfillment(
  p_order_id UUID,
  p_department TEXT,
  p_actor_id UUID,
  p_next_status TEXT
)
RETURNS public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_fulfillment public.order_fulfillments%ROWTYPE;
BEGIN
  IF p_department IS NULL OR p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Department must be bakery or drinks.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_next_status IS NULL OR p_next_status NOT IN ('preparing', 'ready') THEN
    RAISE EXCEPTION 'Invalid fulfillment status transition.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor
  FROM public.users
  WHERE id = p_actor_id
    AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cashier account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;

  IF (p_department = 'bakery' AND v_actor.role <> 'bakery_cashier')
    OR (p_department = 'drinks' AND v_actor.role <> 'drinks_cashier') THEN
    RAISE EXCEPTION 'You can only update your own department.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_order.status IN ('collected', 'served', 'cancelled') THEN
    RAISE EXCEPTION 'Order can no longer be updated.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_fulfillment
  FROM public.order_fulfillments
  WHERE order_id = p_order_id
    AND department = p_department
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Department fulfillment not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_fulfillment.status = 'cancelled' THEN
    RAISE EXCEPTION 'This department fulfillment was cancelled.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_fulfillment.status = p_next_status THEN
    RETURN v_order;
  END IF;

  IF NOT (
    (v_fulfillment.status = 'pending' AND p_next_status = 'preparing')
    OR (v_fulfillment.status = 'preparing' AND p_next_status = 'ready')
  ) THEN
    RAISE EXCEPTION 'Invalid fulfillment status transition.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.order_fulfillments
  SET status = p_next_status,
      handled_by = p_actor_id
  WHERE id = v_fulfillment.id;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id;

  RETURN v_order;
END;
$$;

-- ---------------------------------------------------------------------------
-- Waiter cancellation before any department starts preparing.
-- Later cancellation rules remain an open business question (OQ-03).
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.cancel_customer_order(
  p_order_id UUID,
  p_waiter_id UUID,
  p_reason TEXT
)
RETURNS public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_reason TEXT;
BEGIN
  v_reason := NULLIF(btrim(COALESCE(p_reason, '')), '');

  IF v_reason IS NOT NULL AND char_length(v_reason) > 500 THEN
    RAISE EXCEPTION 'Cancellation reason must be 500 characters or fewer.'
      USING ERRCODE = 'P0001';
  END IF;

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

  IF v_order.status = 'cancelled' THEN
    RETURN v_order;
  END IF;

  IF v_order.status <> 'open' THEN
    RAISE EXCEPTION 'Only open orders can be cancelled.'
      USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.order_fulfillments
    WHERE order_id = p_order_id
      AND status <> 'pending'
  ) THEN
    RAISE EXCEPTION 'Only open orders can be cancelled.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.orders
  SET status = 'cancelled',
      cancelled_at = now()
  WHERE id = p_order_id
  RETURNING * INTO v_order;

  UPDATE public.order_fulfillments
  SET status = 'cancelled'
  WHERE order_id = p_order_id
    AND status <> 'cancelled';

  RETURN v_order;
END;
$$;

-- ---------------------------------------------------------------------------
-- Function privileges: service role only. Flutter clients use Express.
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cancel_customer_order(UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.cancel_customer_order(UUID, UUID, TEXT)
  TO service_role;

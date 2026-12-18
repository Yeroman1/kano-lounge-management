-- Migration 0016: Phase 8 - Item-level drinks preparation
--
-- Phase 7 kept every item in a department synchronized with the department
-- fulfillment status. Phase 8 lets the drinks cashier advance individual drink
-- items while the department fulfillment status is derived from those items.
--
-- Bakery item statuses remain department-synchronized because bakery issuance
-- is quantity-driven. Drinks ingredient consumption is still performed once,
-- when every active drink item has reached ready.

-- ---------------------------------------------------------------------------
-- 1. Fast lookup for derived department status
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_order_items_fulfillment_status
  ON public.order_items (fulfillment_id, item_status);

-- ---------------------------------------------------------------------------
-- 2. Item synchronization: bakery remains grouped, drinks is item-driven.
--    Cancellation always cascades because a cancelled order cannot have active
--    item-level preparation controls.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_order_item_status_from_fulfillment()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.department = 'bakery' OR NEW.status = 'cancelled' THEN
      UPDATE public.order_items
      SET item_status = NEW.status
      WHERE fulfillment_id = NEW.id
        AND item_status <> NEW.status;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Shared, idempotent drinks ingredient consumption.
--
-- The fulfillment lock held by the caller serializes preparation updates. The
-- stock movement lookup also protects against duplicate consumption if the
-- helper is reached twice through different status paths.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.consume_drinks_ingredients(
  p_order_id UUID,
  p_fulfillment_id UUID,
  p_actor_id UUID,
  p_actor_role TEXT
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_requirement RECORD;
  v_balance NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.stock_movements
    WHERE reference_type = 'order_fulfillment'
      AND reference_id = p_fulfillment_id
      AND movement_type = 'ingredient_consume'
  ) THEN
    RETURN;
  END IF;

  FOR v_requirement IN
    SELECT
      ri.ingredient_id,
      SUM(ri.quantity * oi.quantity)::NUMERIC(12, 3) AS required_quantity
      FROM public.order_items oi
      JOIN public.recipes r
        ON r.product_id = oi.product_id
       AND r.is_active = true
      JOIN public.recipe_versions rv
        ON rv.recipe_id = r.id
       AND rv.status = 'active'
      JOIN public.recipe_items ri
        ON ri.recipe_version_id = rv.id
     WHERE oi.fulfillment_id = p_fulfillment_id
       AND oi.item_status <> 'cancelled'
     GROUP BY ri.ingredient_id
     ORDER BY ri.ingredient_id
  LOOP
    INSERT INTO public.ingredient_stock (ingredient_id)
    VALUES (v_requirement.ingredient_id)
    ON CONFLICT (ingredient_id) DO NOTHING;

    SELECT quantity_on_hand
      INTO v_balance
      FROM public.ingredient_stock
     WHERE ingredient_id = v_requirement.ingredient_id
     FOR UPDATE;

    IF v_balance < v_requirement.required_quantity THEN
      RAISE EXCEPTION 'Insufficient ingredient stock for the requested drinks.'
        USING ERRCODE = 'P0001';
    END IF;

    v_after := v_balance - v_requirement.required_quantity;

    UPDATE public.ingredient_stock
       SET quantity_on_hand = v_after
     WHERE ingredient_id = v_requirement.ingredient_id;

    INSERT INTO public.stock_movements (
      ingredient_id,
      movement_type,
      quantity_delta,
      balance_after,
      reference_type,
      reference_id,
      recorded_by
    ) VALUES (
      v_requirement.ingredient_id,
      'ingredient_consume',
      -v_requirement.required_quantity,
      v_after,
      'order_fulfillment',
      p_fulfillment_id,
      p_actor_id
    );
  END LOOP;

  INSERT INTO public.audit_logs (
    actor_id,
    actor_role,
    action,
    entity_type,
    entity_id,
    metadata
  ) VALUES (
    p_actor_id,
    p_actor_role,
    'drinks.ingredients_consumed',
    'order_fulfillment',
    p_fulfillment_id,
    jsonb_build_object(
      'orderId', p_order_id,
      'department', 'drinks'
    )
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Grouped department progression remains supported.
--
-- For drinks the item trigger no longer mirrors grouped status changes, so the
-- RPC updates items explicitly. Individual ready items are never regressed.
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
    OR (v_fulfillment.status = 'pending' AND p_next_status = 'ready' AND p_department = 'bakery')
    OR (v_fulfillment.status = 'preparing' AND p_next_status = 'ready')
  ) THEN
    RAISE EXCEPTION 'Invalid fulfillment status transition.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_department = 'drinks' AND p_next_status = 'preparing' THEN
    UPDATE public.order_items
       SET item_status = 'preparing'
     WHERE fulfillment_id = v_fulfillment.id
       AND item_status = 'pending';
  ELSIF p_department = 'drinks' AND p_next_status = 'ready' THEN
    UPDATE public.order_items
       SET item_status = 'ready'
     WHERE fulfillment_id = v_fulfillment.id
       AND item_status IN ('pending', 'preparing');

    PERFORM public.consume_drinks_ingredients(
      p_order_id,
      v_fulfillment.id,
      p_actor_id,
      v_actor.role
    );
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
-- 5. Individual drinks item preparation.
--
-- The department fulfillment status is derived from active item statuses:
--   all ready/issued -> ready
--   any preparing/ready/issued -> preparing
--   otherwise -> pending
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.update_department_item_status(
  p_order_id UUID,
  p_department TEXT,
  p_order_item_id UUID,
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
  v_item public.order_items%ROWTYPE;
  v_active_count INTEGER;
  v_ready_count INTEGER;
  v_progress_count INTEGER;
  v_next_fulfillment_status TEXT;
  v_previous_fulfillment_status TEXT;
BEGIN
  IF p_department IS NULL OR p_department <> 'drinks' THEN
    RAISE EXCEPTION 'Item-level preparation is only available for drinks.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_next_status IS NULL OR p_next_status NOT IN ('preparing', 'ready') THEN
    RAISE EXCEPTION 'Invalid item status transition.'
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

  IF v_actor.role <> 'drinks_cashier' THEN
    RAISE EXCEPTION 'Only the drinks cashier can update drink items.'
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
    AND department = 'drinks'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Department fulfillment not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_fulfillment.status IN ('cancelled', 'issued') THEN
    RAISE EXCEPTION 'This drinks fulfillment can no longer be prepared.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_item
  FROM public.order_items
  WHERE id = p_order_item_id
    AND fulfillment_id = v_fulfillment.id
    AND order_id = p_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Drink item not found in this fulfillment.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_item.item_status = 'cancelled' THEN
    RAISE EXCEPTION 'Cancelled items cannot be prepared.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_item.item_status = 'issued' THEN
    RAISE EXCEPTION 'Issued items cannot be prepared.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_item.item_status = p_next_status THEN
    RETURN v_order;
  END IF;

  IF NOT (
    (v_item.item_status = 'pending' AND p_next_status = 'preparing')
    OR (v_item.item_status = 'preparing' AND p_next_status = 'ready')
  ) THEN
    RAISE EXCEPTION 'Invalid item status transition.'
      USING ERRCODE = 'P0001';
  END IF;

  v_previous_fulfillment_status := v_fulfillment.status;

  UPDATE public.order_items
     SET item_status = p_next_status
   WHERE id = v_item.id;

  SELECT
    COUNT(*) FILTER (WHERE item_status <> 'cancelled'),
    COUNT(*) FILTER (WHERE item_status IN ('ready', 'issued')),
    COUNT(*) FILTER (WHERE item_status IN ('preparing', 'ready', 'issued'))
  INTO v_active_count, v_ready_count, v_progress_count
  FROM public.order_items
  WHERE fulfillment_id = v_fulfillment.id;

  IF v_active_count = 0 THEN
    v_next_fulfillment_status := 'cancelled';
  ELSIF v_ready_count = v_active_count THEN
    v_next_fulfillment_status := 'ready';
  ELSIF v_progress_count > 0 THEN
    v_next_fulfillment_status := 'preparing';
  ELSE
    v_next_fulfillment_status := 'pending';
  END IF;

  IF v_next_fulfillment_status = 'ready'
    AND v_previous_fulfillment_status <> 'ready' THEN
    PERFORM public.consume_drinks_ingredients(
      p_order_id,
      v_fulfillment.id,
      p_actor_id,
      v_actor.role
    );
  END IF;

  UPDATE public.order_fulfillments
     SET status = v_next_fulfillment_status,
         handled_by = p_actor_id
   WHERE id = v_fulfillment.id;

  INSERT INTO public.audit_logs (
    actor_id,
    actor_role,
    action,
    entity_type,
    entity_id,
    metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'drinks.item_status_changed',
    'order_item',
    v_item.id,
    jsonb_build_object(
      'orderId', p_order_id,
      'fulfillmentId', v_fulfillment.id,
      'productName', v_item.product_name_snapshot,
      'status', p_next_status,
      'fulfillmentStatus', v_next_fulfillment_status
    )
  );

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id;

  RETURN v_order;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Function privileges: service role only. Flutter clients use Express.
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.consume_drinks_ingredients(UUID, UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_drinks_ingredients(UUID, UUID, UUID, TEXT)
  TO service_role;

REVOKE ALL ON FUNCTION public.update_department_item_status(UUID, TEXT, UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_department_item_status(UUID, TEXT, UUID, UUID, TEXT)
  TO service_role;

REVOKE ALL ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  TO service_role;

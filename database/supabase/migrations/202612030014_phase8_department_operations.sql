-- Migration 0014: Phase 8 - Department operations (bakery & drinks cashiers)
--
-- Adds idempotent, transactional product issuance for both departments. Bakery
-- issuance deducts finished product stock. Drinks ingredient consumption is
-- recorded when the drinks department marks a fulfillment ready, reusing the
-- shared ingredient inventory. Every issuance posts a waiter ledger debit.
--
-- Existing Phase 6/7 tables remain the single source of truth. No duplicate
-- product catalog, order, or inventory system is introduced.

-- ---------------------------------------------------------------------------
-- 1. Per-item issued quantity
-- ---------------------------------------------------------------------------

ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS issued_quantity NUMERIC(12, 3) NOT NULL DEFAULT 0;

ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS chk_order_items_issued_quantity;

ALTER TABLE public.order_items
  ADD CONSTRAINT chk_order_items_issued_quantity
  CHECK (issued_quantity >= 0 AND issued_quantity <= quantity);

CREATE INDEX IF NOT EXISTS idx_order_items_fulfillment_issued
  ON public.order_items (fulfillment_id, issued_quantity);

-- ---------------------------------------------------------------------------
-- 2. Immutable issuance records
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.fulfillment_issues (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  fulfillment_id UUID NOT NULL,
  department TEXT NOT NULL CHECK (department IN ('bakery', 'drinks')),
  waiter_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  issued_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  idempotency_key TEXT NOT NULL CHECK (
    char_length(btrim(idempotency_key)) BETWEEN 8 AND 128
  ),
  total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  currency TEXT NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_fulfillment_issues_idempotency
    UNIQUE (fulfillment_id, idempotency_key),
  CONSTRAINT fk_fulfillment_issues_fulfillment_match
    FOREIGN KEY (fulfillment_id, order_id, department)
    REFERENCES public.order_fulfillments(id, order_id, department)
    ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issues_order
  ON public.fulfillment_issues (order_id);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issues_department_created
  ON public.fulfillment_issues (department, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issues_waiter_created
  ON public.fulfillment_issues (waiter_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issues_issued_by
  ON public.fulfillment_issues (issued_by);

CREATE TABLE IF NOT EXISTS public.fulfillment_issue_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  issue_id UUID NOT NULL REFERENCES public.fulfillment_issues(id) ON DELETE RESTRICT,
  order_item_id UUID NOT NULL REFERENCES public.order_items(id) ON DELETE RESTRICT,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  product_name_snapshot TEXT NOT NULL CHECK (char_length(btrim(product_name_snapshot)) > 0),
  unit_of_measure_snapshot TEXT NOT NULL CHECK (char_length(btrim(unit_of_measure_snapshot)) > 0),
  unit_price_snapshot NUMERIC(12, 2) NOT NULL CHECK (unit_price_snapshot >= 0),
  quantity_issued NUMERIC(12, 3) NOT NULL CHECK (quantity_issued > 0),
  line_total NUMERIC(12, 2) NOT NULL CHECK (
    line_total >= 0
    AND line_total = ROUND(unit_price_snapshot * quantity_issued, 2)
  ),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_fulfillment_issue_items_item
    UNIQUE (issue_id, order_item_id)
);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issue_items_issue
  ON public.fulfillment_issue_items (issue_id);

CREATE INDEX IF NOT EXISTS idx_fulfillment_issue_items_order_item
  ON public.fulfillment_issue_items (order_item_id);

CREATE TRIGGER trg_fulfillment_issues_immutable
  BEFORE UPDATE OR DELETE ON public.fulfillment_issues
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

CREATE TRIGGER trg_fulfillment_issue_items_immutable
  BEFORE UPDATE OR DELETE ON public.fulfillment_issue_items
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

-- ---------------------------------------------------------------------------
-- 3. Ledger linkage and idempotency
-- ---------------------------------------------------------------------------

ALTER TABLE public.waiter_ledger_entries
  ADD COLUMN IF NOT EXISTS issue_id UUID
  REFERENCES public.fulfillment_issues(id) ON DELETE RESTRICT;

CREATE UNIQUE INDEX IF NOT EXISTS uq_waiter_ledger_issue
  ON public.waiter_ledger_entries (issue_id)
  WHERE issue_id IS NOT NULL AND entry_type = 'debit_issuance';

-- ---------------------------------------------------------------------------
-- 4. Stock movement idempotency for department operations
-- ---------------------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movements_fulfillment_issue
  ON public.stock_movements (
    reference_type,
    reference_id,
    movement_type,
    COALESCE(product_id, ingredient_id)
  )
  WHERE reference_type = 'fulfillment_issue' AND reference_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movements_order_fulfillment
  ON public.stock_movements (
    reference_type,
    reference_id,
    movement_type,
    COALESCE(product_id, ingredient_id)
  )
  WHERE reference_type = 'order_fulfillment' AND reference_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 5. Recipes may now belong to bakery or drinks products, with ingredients
--    scoped to the product's department. Validation is enforced per item.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.validate_recipe_item_scope()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_department TEXT;
  v_valid BOOLEAN;
BEGIN
  SELECT c.department
    INTO v_department
    FROM public.recipe_versions rv
    JOIN public.recipes r ON r.id = rv.recipe_id
    JOIN public.products p ON p.id = r.product_id
    JOIN public.categories c ON c.id = p.category_id
   WHERE rv.id = NEW.recipe_version_id;

  IF v_department IS NULL THEN
    RAISE EXCEPTION 'Recipe version not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_department = 'bakery' THEN
    SELECT EXISTS (
      SELECT 1
        FROM public.ingredients i
       WHERE i.id = NEW.ingredient_id
         AND i.is_active = true
         AND i.department_scope IN ('bakery', 'shared')
    ) INTO v_valid;

    IF NOT v_valid THEN
      RAISE EXCEPTION 'Recipe ingredients must be active bakery or shared ingredients.'
        USING ERRCODE = 'P0001';
    END IF;
  ELSIF v_department = 'drinks' THEN
    SELECT EXISTS (
      SELECT 1
        FROM public.ingredients i
       WHERE i.id = NEW.ingredient_id
         AND i.is_active = true
         AND i.department_scope IN ('drinks', 'shared')
    ) INTO v_valid;

    IF NOT v_valid THEN
      RAISE EXCEPTION 'Recipe ingredients must be active drinks or shared ingredients.'
        USING ERRCODE = 'P0001';
    END IF;
  ELSE
    RAISE EXCEPTION 'Recipe products must belong to the bakery or drinks department.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_recipe_items_validate_scope ON public.recipe_items;

CREATE TRIGGER trg_recipe_items_validate_scope
  BEFORE INSERT OR UPDATE ON public.recipe_items
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_recipe_item_scope();

-- Replace the Phase 6 version helpers so the hardcoded bakery-only scope check
-- no longer rejects drinks recipes. Scope correctness is enforced by the
-- trigger above for both departments.

CREATE OR REPLACE FUNCTION public.create_recipe_version(
  p_recipe_id UUID,
  p_notes TEXT,
  p_items JSONB,
  p_actor_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_next_number INTEGER;
  v_version_id UUID;
BEGIN
  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can manage recipes.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'At least one recipe ingredient is required.'
      USING ERRCODE = 'P0001';
  END IF;

  PERFORM 1 FROM public.recipes WHERE id = p_recipe_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recipe not found.'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT COALESCE(MAX(version_number), 0) + 1
    INTO v_next_number
    FROM public.recipe_versions
   WHERE recipe_id = p_recipe_id;

  INSERT INTO public.recipe_versions (
    recipe_id, version_number, status, notes, created_by
  ) VALUES (
    p_recipe_id, v_next_number, 'draft', NULLIF(btrim(p_notes), ''), p_actor_id
  )
  RETURNING id INTO v_version_id;

  INSERT INTO public.recipe_items (recipe_version_id, ingredient_id, quantity)
  SELECT
    v_version_id,
    (item->>'ingredientId')::uuid,
    (item->>'quantity')::numeric
  FROM jsonb_array_elements(p_items) AS item;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'recipe.version.created',
    'recipe_version',
    v_version_id,
    jsonb_build_object(
      'recipeId', p_recipe_id,
      'versionNumber', v_next_number,
      'itemCount', jsonb_array_length(p_items)
    )
  );

  RETURN v_version_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_recipe_version(
  p_version_id UUID,
  p_notes TEXT,
  p_items JSONB,
  p_actor_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_version public.recipe_versions%ROWTYPE;
BEGIN
  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can manage recipes.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_version FROM public.recipe_versions
   WHERE id = p_version_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recipe version not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_version.status <> 'draft' THEN
    RAISE EXCEPTION 'Only draft recipe versions can be edited.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'At least one recipe ingredient is required.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.recipe_versions
     SET notes = NULLIF(btrim(p_notes), '')
   WHERE id = p_version_id;

  DELETE FROM public.recipe_items WHERE recipe_version_id = p_version_id;

  INSERT INTO public.recipe_items (recipe_version_id, ingredient_id, quantity)
  SELECT
    p_version_id,
    (item->>'ingredientId')::uuid,
    (item->>'quantity')::numeric
  FROM jsonb_array_elements(p_items) AS item;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'recipe.version.updated',
    'recipe_version',
    p_version_id,
    jsonb_build_object('itemCount', jsonb_array_length(p_items))
  );

  RETURN p_version_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Department progress: bakery may move straight to ready; drinks ready
--    consumes shared ingredient stock for the prepared drinks.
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
  v_requirement RECORD;
  v_balance NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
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

  -- Drinks preparation consumes shared ingredient stock for the full requested
  -- quantity. Recipes are optional; packaged drinks without a recipe consume
  -- nothing. The fulfillment lock plus the same-transaction status change makes
  -- this safe against concurrent preparation requests.
  IF p_department = 'drinks' AND p_next_status = 'ready' THEN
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
       WHERE oi.fulfillment_id = v_fulfillment.id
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
        v_fulfillment.id,
        p_actor_id
      );
    END LOOP;

    INSERT INTO public.audit_logs (
      actor_id, actor_role, action, entity_type, entity_id, metadata
    ) VALUES (
      p_actor_id,
      v_actor.role,
      'drinks.ingredients_consumed',
      'order_fulfillment',
      v_fulfillment.id,
      jsonb_build_object(
        'orderId', p_order_id,
        'department', p_department
      )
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
-- 7. Idempotent, transactional issuance of a department fulfillment
-- ---------------------------------------------------------------------------

DROP FUNCTION IF EXISTS public.issue_department_fulfillment(UUID, TEXT, UUID, TEXT, JSONB);

CREATE OR REPLACE FUNCTION public.issue_department_fulfillment(
  p_order_id UUID,
  p_department TEXT,
  p_actor_id UUID,
  p_idempotency_key TEXT,
  p_items JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_fulfillment public.order_fulfillments%ROWTYPE;
  v_existing public.fulfillment_issues%ROWTYPE;
  v_issue_id UUID;
  v_raw_item JSONB;
  v_item JSONB;
  v_order_item_id UUID;
  v_order_item public.order_items%ROWTYPE;
  v_quantity NUMERIC(12, 3);
  v_line_total NUMERIC(12, 2);
  v_total NUMERIC(12, 2) := 0;
  v_validated JSONB := '[]'::jsonb;
  v_seen UUID[] := ARRAY[]::UUID[];
  v_stock NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
  v_all_issued BOOLEAN;
  v_next_status TEXT;
  v_track_finished BOOLEAN;
BEGIN
  IF p_department IS NULL OR p_department NOT IN ('bakery', 'drinks') THEN
    RAISE EXCEPTION 'Department must be bakery or drinks.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_idempotency_key IS NULL
    OR char_length(btrim(p_idempotency_key)) < 8
    OR char_length(btrim(p_idempotency_key)) > 128 THEN
    RAISE EXCEPTION 'A valid idempotency key is required.'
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
    RAISE EXCEPTION 'You can only issue your own department.'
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

  PERFORM pg_advisory_xact_lock(
    hashtextextended(v_fulfillment.id::TEXT || ':' || btrim(p_idempotency_key), 0)
  );

  SELECT * INTO v_existing
  FROM public.fulfillment_issues
  WHERE fulfillment_id = v_fulfillment.id
    AND idempotency_key = btrim(p_idempotency_key);

  IF FOUND THEN
    RETURN jsonb_build_object(
      'issueId', v_existing.id,
      'orderId', v_existing.order_id,
      'fulfillmentId', v_existing.fulfillment_id,
      'department', v_existing.department,
      'totalAmount', v_existing.total_amount,
      'currency', v_existing.currency,
      'fulfillmentStatus', v_fulfillment.status,
      'idempotent', true
    );
  END IF;

  IF v_fulfillment.status = 'issued' THEN
    RAISE EXCEPTION 'This department fulfillment is already fully issued.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_fulfillment.status <> 'ready' THEN
    RAISE EXCEPTION 'Department fulfillment must be ready before issuance.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_items IS NULL
    OR jsonb_typeof(p_items) <> 'array'
    OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'At least one issued item is required.'
      USING ERRCODE = 'P0001';
  END IF;

  v_issue_id := gen_random_uuid();

  -- First pass: validate ownership, quantities, and snapshots; accumulate total.
  FOR v_raw_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    BEGIN
      v_order_item_id := (v_raw_item->>'orderItemId')::UUID;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION 'Every issued item requires a valid order item id.'
        USING ERRCODE = 'P0001';
    END;

    IF v_order_item_id = ANY(v_seen) THEN
      RAISE EXCEPTION 'Duplicate order item in issuance.'
        USING ERRCODE = 'P0001';
    END IF;
    v_seen := array_append(v_seen, v_order_item_id);

    BEGIN
      v_quantity := (v_raw_item->>'quantity')::NUMERIC;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION 'Issued quantities must be numeric.'
        USING ERRCODE = 'P0001';
    END;

    IF v_quantity IS NULL
      OR v_quantity <= 0
      OR v_quantity <> ROUND(v_quantity, 3) THEN
      RAISE EXCEPTION 'Issued quantities must be positive with at most 3 decimals.'
        USING ERRCODE = 'P0001';
    END IF;

    SELECT * INTO v_order_item
    FROM public.order_items
    WHERE id = v_order_item_id
      AND fulfillment_id = v_fulfillment.id
      AND order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Issued item does not belong to this department fulfillment.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_order_item.item_status = 'cancelled' THEN
      RAISE EXCEPTION 'Cancelled items cannot be issued.'
        USING ERRCODE = 'P0001';
    END IF;

    -- Bakery issuance deducts finished stock, so the product must be tracked.
    -- Untracked products cannot be issued until their stock policy changes.
    IF p_department = 'bakery' THEN
      SELECT track_finished_stock
        INTO v_track_finished
        FROM public.products
       WHERE id = v_order_item.product_id;

      IF v_track_finished IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Bakery products must track finished stock before issuance.'
          USING ERRCODE = 'P0001';
      END IF;
    END IF;

    IF v_order_item.issued_quantity + v_quantity > v_order_item.quantity THEN
      RAISE EXCEPTION 'Issued quantity exceeds the requested quantity.'
        USING ERRCODE = 'P0001';
    END IF;

    v_line_total := ROUND(v_order_item.unit_price_snapshot * v_quantity, 2);
    v_total := v_total + v_line_total;

    v_validated := v_validated || jsonb_build_array(jsonb_build_object(
      'orderItemId', v_order_item.id,
      'productId', v_order_item.product_id,
      'productName', v_order_item.product_name_snapshot,
      'unitOfMeasure', v_order_item.unit_of_measure_snapshot,
      'unitPrice', v_order_item.unit_price_snapshot,
      'quantity', v_quantity,
      'lineTotal', v_line_total
    ));
  END LOOP;

  INSERT INTO public.fulfillment_issues (
    id,
    order_id,
    fulfillment_id,
    department,
    waiter_id,
    issued_by,
    idempotency_key,
    total_amount
  ) VALUES (
    v_issue_id,
    p_order_id,
    v_fulfillment.id,
    p_department,
    v_order.waiter_id,
    p_actor_id,
    btrim(p_idempotency_key),
    v_total
  );

  -- Second pass: write issue lines, deduct bakery stock, advance item progress.
  FOR v_item IN SELECT value FROM jsonb_array_elements(v_validated)
  LOOP
    INSERT INTO public.fulfillment_issue_items (
      issue_id,
      order_item_id,
      product_id,
      product_name_snapshot,
      unit_of_measure_snapshot,
      unit_price_snapshot,
      quantity_issued,
      line_total
    ) VALUES (
      v_issue_id,
      (v_item->>'orderItemId')::UUID,
      (v_item->>'productId')::UUID,
      v_item->>'productName',
      v_item->>'unitOfMeasure',
      (v_item->>'unitPrice')::NUMERIC,
      (v_item->>'quantity')::NUMERIC,
      (v_item->>'lineTotal')::NUMERIC
    );

    IF p_department = 'bakery' THEN
      INSERT INTO public.product_stock (product_id)
      VALUES ((v_item->>'productId')::UUID)
      ON CONFLICT (product_id) DO NOTHING;

      SELECT quantity_on_hand
        INTO v_stock
        FROM public.product_stock
       WHERE product_id = (v_item->>'productId')::UUID
       FOR UPDATE;

      IF v_stock < (v_item->>'quantity')::NUMERIC THEN
        RAISE EXCEPTION 'Insufficient finished stock for the requested issue.'
          USING ERRCODE = 'P0001';
      END IF;

      v_after := v_stock - (v_item->>'quantity')::NUMERIC;

      UPDATE public.product_stock
         SET quantity_on_hand = v_after
       WHERE product_id = (v_item->>'productId')::UUID;

      INSERT INTO public.stock_movements (
        product_id,
        movement_type,
        quantity_delta,
        balance_after,
        reference_type,
        reference_id,
        recorded_by
      ) VALUES (
        (v_item->>'productId')::UUID,
        'sale_issue',
        -((v_item->>'quantity')::NUMERIC),
        v_after,
        'fulfillment_issue',
        v_issue_id,
        p_actor_id
      );
    END IF;

    UPDATE public.order_items
       SET issued_quantity = issued_quantity + (v_item->>'quantity')::NUMERIC,
           item_status = CASE
             WHEN issued_quantity + (v_item->>'quantity')::NUMERIC >= quantity
               THEN 'issued'
             ELSE item_status
           END
     WHERE id = (v_item->>'orderItemId')::UUID;
  END LOOP;

  SELECT NOT EXISTS (
    SELECT 1
      FROM public.order_items
     WHERE fulfillment_id = v_fulfillment.id
       AND item_status <> 'cancelled'
       AND issued_quantity < quantity
  ) INTO v_all_issued;

  v_next_status := CASE WHEN v_all_issued THEN 'issued' ELSE 'ready' END;

  UPDATE public.order_fulfillments
     SET status = v_next_status,
         handled_by = p_actor_id,
         issued_at = CASE WHEN v_all_issued THEN now() ELSE issued_at END
   WHERE id = v_fulfillment.id;

  IF v_total > 0 THEN
    INSERT INTO public.waiter_ledger_entries (
      waiter_id,
      entry_type,
      direction,
      amount,
      currency,
      department,
      order_id,
      fulfillment_id,
      issue_id,
      reference_note,
      recorded_by
    ) VALUES (
      v_order.waiter_id,
      'debit_issuance',
      'debit',
      v_total,
      'ETB',
      p_department,
      p_order_id,
      v_fulfillment.id,
      v_issue_id,
      'Issued ' || p_department || ' items for ' || v_order.order_number,
      p_actor_id
    );
  END IF;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'fulfillment.issued',
    'fulfillment_issue',
    v_issue_id,
    jsonb_build_object(
      'orderId', p_order_id,
      'orderNumber', v_order.order_number,
      'fulfillmentId', v_fulfillment.id,
      'department', p_department,
      'totalAmount', v_total,
      'fulfillmentStatus', v_next_status,
      'itemCount', jsonb_array_length(v_validated)
    )
  );

  RETURN jsonb_build_object(
    'issueId', v_issue_id,
    'orderId', p_order_id,
    'fulfillmentId', v_fulfillment.id,
    'department', p_department,
    'totalAmount', v_total,
    'currency', 'ETB',
    'fulfillmentStatus', v_next_status,
    'idempotent', false
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. Function privileges: service role only. Flutter clients use Express.
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.issue_department_fulfillment(UUID, TEXT, UUID, TEXT, JSONB)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.issue_department_fulfillment(UUID, TEXT, UUID, TEXT, JSONB)
  TO service_role;

-- ---------------------------------------------------------------------------
-- 9. Realtime publication for issuance and stock visibility
-- ---------------------------------------------------------------------------

DO $$
DECLARE
  v_table TEXT;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    FOREACH v_table IN ARRAY ARRAY[
      'fulfillment_issues',
      'fulfillment_issue_items',
      'ingredient_stock',
      'stock_movements'
    ]
    LOOP
      IF NOT EXISTS (
        SELECT 1
          FROM pg_publication_tables
         WHERE pubname = 'supabase_realtime'
           AND schemaname = 'public'
           AND tablename = v_table
      ) THEN
        EXECUTE format(
          'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
          v_table
        );
      END IF;
    END LOOP;
  END IF;
END;
$$;

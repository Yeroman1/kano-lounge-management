-- Migration 0009: Phase 6 - Versioned Recipes, Production Lifecycle, and Stock RPCs
--
-- Additive only. Existing production/stock tables remain the single source of
-- truth. Recipe versions are immutable once active, and all stock mutations are
-- performed through privileged, transactional functions.

-- ---------------------------------------------------------------------------
-- 1. Production batch lifecycle
-- ---------------------------------------------------------------------------

ALTER TABLE public.production_batches
  ADD COLUMN started_at TIMESTAMPTZ,
  ADD COLUMN completed_at TIMESTAMPTZ,
  ADD COLUMN completed_by UUID REFERENCES public.users(id) ON DELETE RESTRICT,
  ADD COLUMN recipe_version_id UUID;

ALTER TABLE public.production_batches
  DROP CONSTRAINT IF EXISTS production_batches_status_check;

ALTER TABLE public.production_batches
  ADD CONSTRAINT production_batches_status_check
  CHECK (status IN ('draft', 'in_progress', 'completed', 'cancelled'));

ALTER TABLE public.production_batches
  ADD CONSTRAINT chk_production_batches_wastage_le_actual
  CHECK (wastage_quantity <= actual_quantity);

CREATE INDEX idx_production_batches_recipe_version
  ON public.production_batches (recipe_version_id)
  WHERE recipe_version_id IS NOT NULL;

CREATE INDEX idx_production_batches_completed_by
  ON public.production_batches (completed_by)
  WHERE completed_by IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 2. Versioned recipes
-- ---------------------------------------------------------------------------

CREATE TABLE public.recipes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL UNIQUE REFERENCES public.products(id) ON DELETE RESTRICT,
  name TEXT NOT NULL CHECK (char_length(btrim(name)) > 0),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_recipes_created_by ON public.recipes (created_by);
CREATE INDEX idx_recipes_active ON public.recipes (is_active);

CREATE TRIGGER trg_recipes_updated_at
  BEFORE UPDATE ON public.recipes
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.recipe_versions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipe_id UUID NOT NULL REFERENCES public.recipes(id) ON DELETE CASCADE,
  version_number INTEGER NOT NULL CHECK (version_number > 0),
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'active', 'archived')),
  notes TEXT,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  activated_at TIMESTAMPTZ,
  CONSTRAINT uq_recipe_versions_number UNIQUE (recipe_id, version_number)
);

CREATE INDEX idx_recipe_versions_recipe_status
  ON public.recipe_versions (recipe_id, status);

CREATE INDEX idx_recipe_versions_created_by
  ON public.recipe_versions (created_by);

CREATE UNIQUE INDEX uq_recipe_versions_one_active
  ON public.recipe_versions (recipe_id)
  WHERE status = 'active';

CREATE TRIGGER trg_recipe_versions_updated_at
  BEFORE UPDATE ON public.recipe_versions
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.recipe_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipe_version_id UUID NOT NULL REFERENCES public.recipe_versions(id) ON DELETE CASCADE,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_recipe_items_version_ingredient UNIQUE (recipe_version_id, ingredient_id)
);

CREATE INDEX idx_recipe_items_version ON public.recipe_items (recipe_version_id);
CREATE INDEX idx_recipe_items_ingredient ON public.recipe_items (ingredient_id);

ALTER TABLE public.production_batches
  ADD CONSTRAINT production_batches_recipe_version_id_fkey
  FOREIGN KEY (recipe_version_id)
  REFERENCES public.recipe_versions(id)
  ON DELETE RESTRICT;

-- ---------------------------------------------------------------------------
-- 3. Stock movement idempotency for production batches
-- ---------------------------------------------------------------------------

CREATE UNIQUE INDEX uq_stock_movements_production_reference
  ON public.stock_movements (
    reference_type,
    reference_id,
    movement_type,
    COALESCE(product_id, ingredient_id)
  )
  WHERE reference_type = 'production_batch' AND reference_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 4. Ingredient stock bootstrap
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_ingredient_stock_row()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO public.ingredient_stock (ingredient_id)
  VALUES (NEW.id)
  ON CONFLICT (ingredient_id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_ingredients_create_stock
  AFTER INSERT ON public.ingredients
  FOR EACH ROW
  EXECUTE FUNCTION public.create_ingredient_stock_row();

INSERT INTO public.ingredient_stock (ingredient_id)
SELECT id FROM public.ingredients
ON CONFLICT (ingredient_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 5. Row Level Security for new tables
-- ---------------------------------------------------------------------------

ALTER TABLE public.recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipe_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipe_items ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.recipes, public.recipe_versions, public.recipe_items FROM anon;
GRANT SELECT ON public.recipes, public.recipe_versions, public.recipe_items TO authenticated;
GRANT ALL ON public.recipes, public.recipe_versions, public.recipe_items TO service_role;

CREATE POLICY recipes_select_admin_or_baker
  ON public.recipes
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

CREATE POLICY recipe_versions_select_admin_or_baker
  ON public.recipe_versions
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

CREATE POLICY recipe_items_select_admin_or_baker
  ON public.recipe_items
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

-- ---------------------------------------------------------------------------
-- 6. Privileged stock and production functions
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.record_ingredient_purchase(
  p_ingredient_id UUID,
  p_quantity NUMERIC,
  p_reason TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_ingredient public.ingredients%ROWTYPE;
  v_balance NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
BEGIN
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Purchase quantity must be greater than zero.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can record ingredient purchases.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_ingredient FROM public.ingredients
   WHERE id = p_ingredient_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ingredient not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF NOT v_ingredient.is_active THEN
    RAISE EXCEPTION 'Ingredient is inactive.'
      USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.ingredient_stock (ingredient_id)
  VALUES (p_ingredient_id)
  ON CONFLICT (ingredient_id) DO NOTHING;

  SELECT quantity_on_hand INTO v_balance
    FROM public.ingredient_stock
   WHERE ingredient_id = p_ingredient_id
   FOR UPDATE;

  v_after := v_balance + p_quantity;

  UPDATE public.ingredient_stock
     SET quantity_on_hand = v_after
   WHERE ingredient_id = p_ingredient_id;

  INSERT INTO public.stock_movements (
    ingredient_id,
    movement_type,
    quantity_delta,
    balance_after,
    reference_type,
    reason,
    recorded_by
  ) VALUES (
    p_ingredient_id,
    'purchase_in',
    p_quantity,
    v_after,
    'manual_purchase',
    NULLIF(btrim(p_reason), ''),
    p_actor_id
  );

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'inventory.ingredient.purchase_recorded',
    'ingredient',
    p_ingredient_id,
    jsonb_build_object(
      'quantity', p_quantity,
      'balanceAfter', v_after,
      'reason', NULLIF(btrim(p_reason), '')
    )
  );

  RETURN jsonb_build_object(
    'ingredientId', p_ingredient_id,
    'quantityOnHand', v_after
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_stock_adjustment(
  p_ingredient_id UUID,
  p_new_quantity NUMERIC,
  p_reason TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_balance NUMERIC(12, 3);
  v_delta NUMERIC(12, 3);
BEGIN
  IF p_new_quantity IS NULL OR p_new_quantity < 0 THEN
    RAISE EXCEPTION 'Adjusted quantity cannot be negative.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_reason IS NULL OR char_length(btrim(p_reason)) = 0 THEN
    RAISE EXCEPTION 'A reason is required for a stock adjustment.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can adjust stock.'
      USING ERRCODE = 'P0001';
  END IF;

  PERFORM 1 FROM public.ingredients WHERE id = p_ingredient_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ingredient not found.'
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.ingredient_stock (ingredient_id)
  VALUES (p_ingredient_id)
  ON CONFLICT (ingredient_id) DO NOTHING;

  SELECT quantity_on_hand INTO v_balance
    FROM public.ingredient_stock
   WHERE ingredient_id = p_ingredient_id
   FOR UPDATE;

  v_delta := p_new_quantity - v_balance;
  IF v_delta = 0 THEN
    RETURN jsonb_build_object(
      'ingredientId', p_ingredient_id,
      'quantityOnHand', v_balance,
      'changed', false
    );
  END IF;

  UPDATE public.ingredient_stock
     SET quantity_on_hand = p_new_quantity
   WHERE ingredient_id = p_ingredient_id;

  INSERT INTO public.stock_movements (
    ingredient_id,
    movement_type,
    quantity_delta,
    balance_after,
    reference_type,
    reason,
    recorded_by
  ) VALUES (
    p_ingredient_id,
    'adjustment',
    v_delta,
    p_new_quantity,
    'manual_adjustment',
    btrim(p_reason),
    p_actor_id
  );

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'inventory.ingredient.adjusted',
    'ingredient',
    p_ingredient_id,
    jsonb_build_object(
      'delta', v_delta,
      'balanceAfter', p_new_quantity,
      'reason', btrim(p_reason)
    )
  );

  RETURN jsonb_build_object(
    'ingredientId', p_ingredient_id,
    'quantityOnHand', p_new_quantity,
    'changed', true
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_product_stock_adjustment(
  p_product_id UUID,
  p_new_quantity NUMERIC,
  p_reason TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_category_department TEXT;
  v_track_finished_stock BOOLEAN;
  v_balance NUMERIC(12, 3);
  v_delta NUMERIC(12, 3);
BEGIN
  IF p_new_quantity IS NULL OR p_new_quantity < 0 THEN
    RAISE EXCEPTION 'Adjusted quantity cannot be negative.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_reason IS NULL OR char_length(btrim(p_reason)) = 0 THEN
    RAISE EXCEPTION 'A reason is required for a stock adjustment.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can adjust finished stock.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT c.department, p.track_finished_stock
    INTO v_category_department, v_track_finished_stock
    FROM public.products p
    JOIN public.categories c ON c.id = p.category_id
   WHERE p.id = p_product_id
   FOR UPDATE OF p;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Product not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_category_department <> 'bakery' OR NOT v_track_finished_stock THEN
    RAISE EXCEPTION 'Finished stock adjustments are limited to tracked bakery products.'
      USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.product_stock (product_id)
  VALUES (p_product_id)
  ON CONFLICT (product_id) DO NOTHING;

  SELECT quantity_on_hand INTO v_balance
    FROM public.product_stock
   WHERE product_id = p_product_id
   FOR UPDATE;

  v_delta := p_new_quantity - v_balance;
  IF v_delta = 0 THEN
    RETURN jsonb_build_object(
      'productId', p_product_id,
      'quantityOnHand', v_balance,
      'changed', false
    );
  END IF;

  UPDATE public.product_stock
     SET quantity_on_hand = p_new_quantity
   WHERE product_id = p_product_id;

  INSERT INTO public.stock_movements (
    product_id,
    movement_type,
    quantity_delta,
    balance_after,
    reference_type,
    reason,
    recorded_by
  ) VALUES (
    p_product_id,
    'adjustment',
    v_delta,
    p_new_quantity,
    'manual_adjustment',
    btrim(p_reason),
    p_actor_id
  );

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'inventory.product_stock.adjusted',
    'product',
    p_product_id,
    jsonb_build_object(
      'delta', v_delta,
      'balanceAfter', p_new_quantity,
      'reason', btrim(p_reason)
    )
  );

  RETURN jsonb_build_object(
    'productId', p_product_id,
    'quantityOnHand', p_new_quantity,
    'changed', true
  );
END;
$$;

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

  IF EXISTS (
    SELECT 1
      FROM jsonb_array_elements(p_items) AS item
      LEFT JOIN public.ingredients i
        ON i.id = (item->>'ingredientId')::uuid
     WHERE i.id IS NULL
        OR NOT i.is_active
        OR i.department_scope NOT IN ('bakery', 'shared')
  ) THEN
    RAISE EXCEPTION 'Recipe ingredients must be active bakery or shared ingredients.'
      USING ERRCODE = 'P0001';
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

  IF EXISTS (
    SELECT 1
      FROM jsonb_array_elements(p_items) AS item
      LEFT JOIN public.ingredients i
        ON i.id = (item->>'ingredientId')::uuid
     WHERE i.id IS NULL
        OR NOT i.is_active
        OR i.department_scope NOT IN ('bakery', 'shared')
  ) THEN
    RAISE EXCEPTION 'Recipe ingredients must be active bakery or shared ingredients.'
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

CREATE OR REPLACE FUNCTION public.activate_recipe_version(
  p_version_id UUID,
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
    RAISE EXCEPTION 'Only an administrator can activate recipes.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_version FROM public.recipe_versions
   WHERE id = p_version_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recipe version not found.'
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.recipe_versions
     SET status = 'archived'
   WHERE recipe_id = v_version.recipe_id
     AND status = 'active'
     AND id <> p_version_id;

  UPDATE public.recipe_versions
     SET status = 'active',
         activated_at = now()
   WHERE id = p_version_id;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'recipe.version.activated',
    'recipe_version',
    p_version_id,
    jsonb_build_object(
      'recipeId', v_version.recipe_id,
      'versionNumber', v_version.version_number
    )
  );

  RETURN p_version_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_production_batch_consumptions(
  p_batch_id UUID,
  p_actor_id UUID,
  p_items JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_batch public.production_batches%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Baker account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'baker' THEN
    RAISE EXCEPTION 'Only a baker can record production consumption.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_batch FROM public.production_batches
   WHERE id = p_batch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production batch not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_batch.baker_id <> p_actor_id THEN
    RAISE EXCEPTION 'You can only edit your own production batches.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_batch.status NOT IN ('draft', 'in_progress') THEN
    RAISE EXCEPTION 'Consumption can only be changed on draft or in-progress batches.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Consumption items must be an array.'
      USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM jsonb_array_elements(p_items) AS item
      LEFT JOIN public.ingredients i
        ON i.id = (item->>'ingredientId')::uuid
     WHERE i.id IS NULL
        OR NOT i.is_active
        OR i.department_scope NOT IN ('bakery', 'shared')
  ) THEN
    RAISE EXCEPTION 'Consumed ingredients must be active bakery or shared ingredients.'
      USING ERRCODE = 'P0001';
  END IF;

  DELETE FROM public.production_consumptions WHERE batch_id = p_batch_id;

  INSERT INTO public.production_consumptions (batch_id, ingredient_id, quantity_used)
  SELECT
    p_batch_id,
    (item->>'ingredientId')::uuid,
    (item->>'quantityUsed')::numeric
  FROM jsonb_array_elements(p_items) AS item;

  SELECT COUNT(*) INTO v_count
    FROM public.production_consumptions
   WHERE batch_id = p_batch_id;

  RETURN jsonb_build_object(
    'batchId', p_batch_id,
    'itemCount', v_count
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_production_batch(
  p_batch_id UUID,
  p_actor_id UUID,
  p_actual_quantity NUMERIC,
  p_wastage_quantity NUMERIC,
  p_consumptions JSONB,
  p_notes TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_batch public.production_batches%ROWTYPE;
  v_product public.products%ROWTYPE;
  v_department TEXT;
  v_consumption RECORD;
  v_balance NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
  v_after_wastage NUMERIC(12, 3);
BEGIN
  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Baker account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'baker' THEN
    RAISE EXCEPTION 'Only a baker can complete a production batch.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_batch FROM public.production_batches
   WHERE id = p_batch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production batch not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_batch.baker_id <> p_actor_id THEN
    RAISE EXCEPTION 'You can only complete your own production batches.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_batch.status = 'completed' THEN
    RETURN jsonb_build_object(
      'batchId', v_batch.id,
      'status', v_batch.status,
      'idempotent', true
    );
  END IF;
  IF v_batch.status = 'cancelled' THEN
    RAISE EXCEPTION 'A cancelled production batch cannot be completed.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_batch.status NOT IN ('draft', 'in_progress') THEN
    RAISE EXCEPTION 'This production batch cannot be completed from its current status.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_actual_quantity IS NULL OR p_actual_quantity <= 0 THEN
    RAISE EXCEPTION 'Actual produced quantity must be greater than zero.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_wastage_quantity IS NULL OR p_wastage_quantity < 0 THEN
    RAISE EXCEPTION 'Wastage quantity cannot be negative.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_wastage_quantity > p_actual_quantity THEN
    RAISE EXCEPTION 'Wastage quantity cannot exceed the actual produced quantity.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_product FROM public.products WHERE id = v_batch.product_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Batch product not found.'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT department INTO v_department
    FROM public.categories
   WHERE id = v_product.category_id;

  IF v_department <> 'bakery' OR NOT v_product.track_finished_stock THEN
    RAISE EXCEPTION 'Production batches require a tracked bakery product.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_consumptions IS NOT NULL THEN
    IF jsonb_typeof(p_consumptions) <> 'array' THEN
      RAISE EXCEPTION 'Consumption items must be an array.'
        USING ERRCODE = 'P0001';
    END IF;

    IF EXISTS (
      SELECT 1
        FROM jsonb_array_elements(p_consumptions) AS item
        LEFT JOIN public.ingredients i
          ON i.id = (item->>'ingredientId')::uuid
       WHERE i.id IS NULL
          OR NOT i.is_active
          OR i.department_scope NOT IN ('bakery', 'shared')
    ) THEN
      RAISE EXCEPTION 'Consumed ingredients must be active bakery or shared ingredients.'
        USING ERRCODE = 'P0001';
    END IF;

    DELETE FROM public.production_consumptions WHERE batch_id = p_batch_id;

    INSERT INTO public.production_consumptions (batch_id, ingredient_id, quantity_used)
    SELECT
      p_batch_id,
      (item->>'ingredientId')::uuid,
      (item->>'quantityUsed')::numeric
    FROM jsonb_array_elements(p_consumptions) AS item;
  END IF;

  INSERT INTO public.ingredient_stock (ingredient_id)
  SELECT DISTINCT c.ingredient_id
    FROM public.production_consumptions c
   WHERE c.batch_id = p_batch_id
  ON CONFLICT (ingredient_id) DO NOTHING;

  FOR v_consumption IN
    SELECT c.ingredient_id, c.quantity_used
      FROM public.production_consumptions c
     WHERE c.batch_id = p_batch_id
     ORDER BY c.ingredient_id
  LOOP
    SELECT quantity_on_hand INTO v_balance
      FROM public.ingredient_stock
     WHERE ingredient_id = v_consumption.ingredient_id
     FOR UPDATE;

    IF v_balance < v_consumption.quantity_used THEN
      RAISE EXCEPTION 'Insufficient stock for ingredient %.', v_consumption.ingredient_id
        USING ERRCODE = 'P0001';
    END IF;

    v_after := v_balance - v_consumption.quantity_used;

    UPDATE public.ingredient_stock
       SET quantity_on_hand = v_after
     WHERE ingredient_id = v_consumption.ingredient_id;

    INSERT INTO public.stock_movements (
      ingredient_id,
      movement_type,
      quantity_delta,
      balance_after,
      reference_type,
      reference_id,
      recorded_by
    ) VALUES (
      v_consumption.ingredient_id,
      'ingredient_consume',
      -v_consumption.quantity_used,
      v_after,
      'production_batch',
      p_batch_id,
      p_actor_id
    );
  END LOOP;

  INSERT INTO public.product_stock (product_id)
  VALUES (v_batch.product_id)
  ON CONFLICT (product_id) DO NOTHING;

  SELECT quantity_on_hand INTO v_balance
    FROM public.product_stock
   WHERE product_id = v_batch.product_id
   FOR UPDATE;

  v_after := v_balance + p_actual_quantity;
  v_after_wastage := v_after - p_wastage_quantity;

  UPDATE public.product_stock
     SET quantity_on_hand = v_after_wastage
   WHERE product_id = v_batch.product_id;

  INSERT INTO public.stock_movements (
    product_id,
    movement_type,
    quantity_delta,
    balance_after,
    reference_type,
    reference_id,
    recorded_by
  ) VALUES (
    v_batch.product_id,
    'production_in',
    p_actual_quantity,
    v_after,
    'production_batch',
    p_batch_id,
    p_actor_id
  );

  IF p_wastage_quantity > 0 THEN
    INSERT INTO public.stock_movements (
      product_id,
      movement_type,
      quantity_delta,
      balance_after,
      reference_type,
      reference_id,
      reason,
      recorded_by
    ) VALUES (
      v_batch.product_id,
      'wastage',
      -p_wastage_quantity,
      v_after_wastage,
      'production_batch',
      p_batch_id,
      'Production wastage for batch ' || v_batch.batch_code,
      p_actor_id
    );
  END IF;

  UPDATE public.production_batches
     SET actual_quantity = p_actual_quantity,
         wastage_quantity = p_wastage_quantity,
         notes = COALESCE(NULLIF(btrim(p_notes), ''), notes),
         status = 'completed',
         started_at = COALESCE(started_at, now()),
         completed_at = now(),
         completed_by = p_actor_id
   WHERE id = p_batch_id;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'production.batch.completed',
    'production_batch',
    p_batch_id,
    jsonb_build_object(
      'batchCode', v_batch.batch_code,
      'productId', v_batch.product_id,
      'actualQuantity', p_actual_quantity,
      'wastageQuantity', p_wastage_quantity,
      'finishedBalance', v_after_wastage
    )
  );

  RETURN jsonb_build_object(
    'batchId', p_batch_id,
    'status', 'completed',
    'idempotent', false,
    'finishedBalance', v_after_wastage
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Function privileges
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.record_ingredient_purchase(UUID, NUMERIC, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_stock_adjustment(UUID, NUMERIC, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_product_stock_adjustment(UUID, NUMERIC, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_recipe_version(UUID, TEXT, JSONB, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.update_recipe_version(UUID, TEXT, JSONB, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.activate_recipe_version(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.save_production_batch_consumptions(UUID, UUID, JSONB)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_production_batch(UUID, UUID, NUMERIC, NUMERIC, JSONB, TEXT)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.record_ingredient_purchase(UUID, NUMERIC, TEXT, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.record_stock_adjustment(UUID, NUMERIC, TEXT, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.record_product_stock_adjustment(UUID, NUMERIC, TEXT, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.create_recipe_version(UUID, TEXT, JSONB, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.update_recipe_version(UUID, TEXT, JSONB, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.activate_recipe_version(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.save_production_batch_consumptions(UUID, UUID, JSONB)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_production_batch(UUID, UUID, NUMERIC, NUMERIC, JSONB, TEXT)
  TO service_role;

-- Realtime publication (optional; only when the publication exists).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.production_batches;
  END IF;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END;
$$;

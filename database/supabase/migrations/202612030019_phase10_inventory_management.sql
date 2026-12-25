-- Migration 0019: Phase 10 - Centralized Inventory Management
--
-- Extends the existing ingredient, finished product stock, and immutable stock
-- movement ledger tables without duplicating central menu catalogs or recipes.
-- Adds inventory categories, validated base-unit conversions, supplier stock
-- receipts with cost tracking, enhanced movement metadata (previous balance,
-- unit, reversal links, idempotency), persistent de-duplicated low-stock alerts,
-- and drinks/bakery recipe ingredient-scope alignment.

-- ---------------------------------------------------------------------------
-- 1. Inventory categories (physical stock grouping, separate from menu)
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.inventory_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL CHECK (char_length(btrim(name)) > 0),
  department_scope TEXT NOT NULL
    CHECK (department_scope IN ('bakery', 'drinks', 'shared')),
  description TEXT,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_inventory_categories_name_lower
  ON public.inventory_categories (LOWER(btrim(name)));

CREATE INDEX IF NOT EXISTS idx_inventory_categories_scope_active
  ON public.inventory_categories (department_scope, is_active, sort_order, name);

DROP TRIGGER IF EXISTS trg_inventory_categories_updated_at
  ON public.inventory_categories;

CREATE TRIGGER trg_inventory_categories_updated_at
  BEFORE UPDATE ON public.inventory_categories
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.ingredients
  ADD COLUMN IF NOT EXISTS category_id UUID
    REFERENCES public.inventory_categories(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS latest_unit_cost_etb NUMERIC(12, 2)
    CHECK (latest_unit_cost_etb IS NULL OR latest_unit_cost_etb >= 0),
  ADD COLUMN IF NOT EXISTS average_unit_cost_etb NUMERIC(12, 4)
    CHECK (average_unit_cost_etb IS NULL OR average_unit_cost_etb >= 0);

CREATE INDEX IF NOT EXISTS idx_ingredients_category
  ON public.ingredients (category_id)
  WHERE category_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 2. Unit normalization and validated base-unit conversion
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.normalize_inventory_unit(p_unit TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_trimmed TEXT;
  v_lower TEXT;
BEGIN
  IF p_unit IS NULL OR char_length(btrim(p_unit)) = 0 THEN
    RAISE EXCEPTION 'Unit of measure is required.'
      USING ERRCODE = 'P0001';
  END IF;

  v_trimmed := btrim(p_unit);
  v_lower := lower(v_trimmed);

  RETURN CASE
    WHEN v_lower IN ('kg', 'kilogram', 'kilograms') THEN 'kg'
    WHEN v_lower IN ('g', 'gram', 'grams') THEN 'g'
    WHEN v_lower IN ('l', 'liter', 'liters', 'litre', 'litres') THEN 'L'
    WHEN v_lower IN ('ml', 'milliliter', 'milliliters', 'millilitre', 'millilitres') THEN 'ml'
    WHEN v_lower IN ('piece', 'pieces', 'pc', 'pcs') THEN 'piece'
    WHEN v_lower IN ('pack', 'packs', 'packet', 'packets') THEN 'pack'
    WHEN v_lower IN ('bottle', 'bottles') THEN 'bottle'
    ELSE v_trimmed
  END;
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_inventory_quantity(
  p_quantity NUMERIC,
  p_from_unit TEXT,
  p_to_unit TEXT
)
RETURNS NUMERIC(12, 3)
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_from TEXT;
  v_to TEXT;
  v_result NUMERIC;
BEGIN
  IF p_quantity IS NULL OR p_quantity < 0 THEN
    RAISE EXCEPTION 'Quantity must be zero or positive.'
      USING ERRCODE = 'P0001';
  END IF;

  v_from := public.normalize_inventory_unit(p_from_unit);
  v_to := public.normalize_inventory_unit(p_to_unit);

  IF lower(v_from) = lower(v_to) THEN
    v_result := p_quantity;
  ELSIF v_from = 'kg' AND v_to = 'g' THEN
    v_result := p_quantity * 1000;
  ELSIF v_from = 'g' AND v_to = 'kg' THEN
    v_result := p_quantity / 1000;
  ELSIF v_from = 'L' AND v_to = 'ml' THEN
    v_result := p_quantity * 1000;
  ELSIF v_from = 'ml' AND v_to = 'L' THEN
    v_result := p_quantity / 1000;
  ELSE
    RAISE EXCEPTION 'Incompatible unit conversion from "%" to "%".', p_from_unit, p_to_unit
      USING ERRCODE = 'P0001';
  END IF;

  RETURN round(v_result, 3)::NUMERIC(12, 3);
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Immutable supplier stock receipts
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.stock_receipts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  quantity_received NUMERIC(12, 3) NOT NULL CHECK (quantity_received > 0),
  unit_of_measure TEXT NOT NULL CHECK (char_length(btrim(unit_of_measure)) > 0),
  base_quantity NUMERIC(12, 3) NOT NULL CHECK (base_quantity > 0),
  ingredient_unit TEXT NOT NULL CHECK (char_length(btrim(ingredient_unit)) > 0),
  supplier_name TEXT CHECK (supplier_name IS NULL OR char_length(btrim(supplier_name)) > 0),
  total_cost_etb NUMERIC(12, 2) CHECK (total_cost_etb IS NULL OR total_cost_etb >= 0),
  unit_cost_etb NUMERIC(12, 4) CHECK (unit_cost_etb IS NULL OR unit_cost_etb >= 0),
  received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  delivery_reference TEXT,
  is_partial_delivery BOOLEAN NOT NULL DEFAULT false,
  notes TEXT,
  idempotency_key TEXT,
  received_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_stock_receipts_ingredient_received
  ON public.stock_receipts (ingredient_id, received_at DESC);

CREATE INDEX IF NOT EXISTS idx_stock_receipts_received_by
  ON public.stock_receipts (received_by, received_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_receipts_idempotency
  ON public.stock_receipts (idempotency_key)
  WHERE idempotency_key IS NOT NULL;

DROP TRIGGER IF EXISTS trg_stock_receipts_immutable
  ON public.stock_receipts;

CREATE TRIGGER trg_stock_receipts_immutable
  BEFORE UPDATE OR DELETE ON public.stock_receipts
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

-- ---------------------------------------------------------------------------
-- 4. Stock movement ledger enhancements (append-only preserved)
-- ---------------------------------------------------------------------------

DO $$
DECLARE
  v_constraint TEXT;
BEGIN
  FOR v_constraint IN
    SELECT c.conname
      FROM pg_constraint c
      JOIN pg_class t ON t.oid = c.conrelid
      JOIN pg_namespace n ON n.oid = t.relnamespace
     WHERE n.nspname = 'public'
       AND t.relname = 'stock_movements'
       AND c.contype = 'c'
       AND pg_get_constraintdef(c.oid) ILIKE '%movement_type%'
  LOOP
    EXECUTE format(
      'ALTER TABLE public.stock_movements DROP CONSTRAINT %I',
      v_constraint
    );
  END LOOP;
END;
$$;

ALTER TABLE public.stock_movements
  ADD COLUMN IF NOT EXISTS unit_of_measure TEXT,
  ADD COLUMN IF NOT EXISTS previous_balance NUMERIC(12, 3),
  ADD COLUMN IF NOT EXISTS input_quantity NUMERIC(12, 3),
  ADD COLUMN IF NOT EXISTS input_unit TEXT,
  ADD COLUMN IF NOT EXISTS unit_cost_etb NUMERIC(12, 4),
  ADD COLUMN IF NOT EXISTS total_cost_etb NUMERIC(12, 2),
  ADD COLUMN IF NOT EXISTS related_movement_id UUID
    REFERENCES public.stock_movements(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS idempotency_key TEXT;

ALTER TABLE public.stock_movements
  ADD CONSTRAINT chk_stock_movements_type
  CHECK (
    movement_type IN (
      'purchase_in',
      'production_in',
      'ingredient_consume',
      'sale_issue',
      'wastage',
      'adjustment',
      'reversal'
    )
  );

ALTER TABLE public.stock_movements
  ADD CONSTRAINT chk_stock_movements_reason_required
  CHECK (
    movement_type NOT IN ('wastage', 'adjustment', 'reversal')
    OR (reason IS NOT NULL AND char_length(btrim(reason)) > 0)
  );

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movements_reversal_target
  ON public.stock_movements (related_movement_id)
  WHERE movement_type = 'reversal' AND related_movement_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movements_idempotency
  ON public.stock_movements (movement_type, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_stock_movements_type_created
  ON public.stock_movements (movement_type, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_stock_movements_created
  ON public.stock_movements (created_at DESC);

CREATE OR REPLACE FUNCTION public.enrich_stock_movement_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_unit TEXT;
BEGIN
  IF NEW.previous_balance IS NULL THEN
    NEW.previous_balance := NEW.balance_after - NEW.quantity_delta;
  END IF;

  IF NEW.unit_of_measure IS NULL THEN
    IF NEW.ingredient_id IS NOT NULL THEN
      SELECT unit_of_measure INTO v_unit
        FROM public.ingredients
       WHERE id = NEW.ingredient_id;
    ELSIF NEW.product_id IS NOT NULL THEN
      SELECT unit_of_measure INTO v_unit
        FROM public.products
       WHERE id = NEW.product_id;
    END IF;
    NEW.unit_of_measure := v_unit;
  END IF;

  IF NEW.input_quantity IS NULL THEN
    NEW.input_quantity := NEW.quantity_delta;
  END IF;

  IF NEW.input_unit IS NULL THEN
    NEW.input_unit := NEW.unit_of_measure;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_stock_movements_enrich_defaults
  ON public.stock_movements;

CREATE TRIGGER trg_stock_movements_enrich_defaults
  BEFORE INSERT ON public.stock_movements
  FOR EACH ROW
  EXECUTE FUNCTION public.enrich_stock_movement_defaults();

-- ---------------------------------------------------------------------------
-- 5. Persistent, de-duplicated low-stock alerts
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.low_stock_alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  item_type TEXT NOT NULL CHECK (item_type IN ('ingredient', 'product')),
  ingredient_id UUID REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  product_id UUID REFERENCES public.products(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'resolved')),
  current_quantity NUMERIC(12, 3) NOT NULL CHECK (current_quantity >= 0),
  threshold_quantity NUMERIC(12, 3) NOT NULL CHECK (threshold_quantity > 0),
  triggered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_low_stock_alerts_single_target CHECK (
    (item_type = 'ingredient' AND ingredient_id IS NOT NULL AND product_id IS NULL)
    OR (item_type = 'product' AND product_id IS NOT NULL AND ingredient_id IS NULL)
  )
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_low_stock_alerts_active_ingredient
  ON public.low_stock_alerts (ingredient_id)
  WHERE status = 'active' AND ingredient_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_low_stock_alerts_active_product
  ON public.low_stock_alerts (product_id)
  WHERE status = 'active' AND product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_low_stock_alerts_status_triggered
  ON public.low_stock_alerts (status, triggered_at DESC);

CREATE OR REPLACE FUNCTION public.sync_ingredient_low_stock_alert(
  p_ingredient_id UUID
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_threshold NUMERIC(12, 3);
  v_is_active BOOLEAN;
  v_qty NUMERIC(12, 3);
BEGIN
  SELECT i.low_stock_threshold, i.is_active, COALESCE(s.quantity_on_hand, 0)
    INTO v_threshold, v_is_active, v_qty
    FROM public.ingredients i
    LEFT JOIN public.ingredient_stock s ON s.ingredient_id = i.id
   WHERE i.id = p_ingredient_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_is_active AND v_threshold > 0 AND v_qty <= v_threshold THEN
    INSERT INTO public.low_stock_alerts (
      item_type,
      ingredient_id,
      status,
      current_quantity,
      threshold_quantity
    ) VALUES (
      'ingredient',
      p_ingredient_id,
      'active',
      v_qty,
      v_threshold
    )
    ON CONFLICT (ingredient_id)
      WHERE status = 'active' AND ingredient_id IS NOT NULL
    DO UPDATE SET
      current_quantity = EXCLUDED.current_quantity,
      threshold_quantity = EXCLUDED.threshold_quantity,
      updated_at = now();
  ELSE
    UPDATE public.low_stock_alerts
       SET status = 'resolved',
           current_quantity = COALESCE(v_qty, 0),
           resolved_at = now(),
           updated_at = now()
     WHERE ingredient_id = p_ingredient_id
       AND status = 'active';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_product_low_stock_alert(
  p_product_id UUID
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_threshold NUMERIC(12, 3);
  v_is_active BOOLEAN;
  v_track BOOLEAN;
  v_qty NUMERIC(12, 3);
BEGIN
  SELECT
    p.low_stock_threshold,
    p.is_active,
    p.track_finished_stock,
    COALESCE(s.quantity_on_hand, 0)
    INTO v_threshold, v_is_active, v_track, v_qty
    FROM public.products p
    LEFT JOIN public.product_stock s ON s.product_id = p.id
   WHERE p.id = p_product_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_is_active AND v_track AND v_threshold > 0 AND v_qty <= v_threshold THEN
    INSERT INTO public.low_stock_alerts (
      item_type,
      product_id,
      status,
      current_quantity,
      threshold_quantity
    ) VALUES (
      'product',
      p_product_id,
      'active',
      v_qty,
      v_threshold
    )
    ON CONFLICT (product_id)
      WHERE status = 'active' AND product_id IS NOT NULL
    DO UPDATE SET
      current_quantity = EXCLUDED.current_quantity,
      threshold_quantity = EXCLUDED.threshold_quantity,
      updated_at = now();
  ELSE
    UPDATE public.low_stock_alerts
       SET status = 'resolved',
           current_quantity = COALESCE(v_qty, 0),
           resolved_at = now(),
           updated_at = now()
     WHERE product_id = p_product_id
       AND status = 'active';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_ingredient_alert_from_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM public.sync_ingredient_low_stock_alert(NEW.ingredient_id);
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_ingredient_alert_from_item()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM public.sync_ingredient_low_stock_alert(NEW.id);
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_product_alert_from_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM public.sync_product_low_stock_alert(NEW.product_id);
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_product_alert_from_item()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM public.sync_product_low_stock_alert(NEW.id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ingredient_stock_low_alert ON public.ingredient_stock;
CREATE TRIGGER trg_ingredient_stock_low_alert
  AFTER INSERT OR UPDATE OF quantity_on_hand ON public.ingredient_stock
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_ingredient_alert_from_stock();

DROP TRIGGER IF EXISTS trg_ingredients_low_alert ON public.ingredients;
CREATE TRIGGER trg_ingredients_low_alert
  AFTER INSERT OR UPDATE OF low_stock_threshold, is_active ON public.ingredients
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_ingredient_alert_from_item();

DROP TRIGGER IF EXISTS trg_product_stock_low_alert ON public.product_stock;
CREATE TRIGGER trg_product_stock_low_alert
  AFTER INSERT OR UPDATE OF quantity_on_hand ON public.product_stock
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_product_alert_from_stock();

DROP TRIGGER IF EXISTS trg_products_low_alert ON public.products;
CREATE TRIGGER trg_products_low_alert
  AFTER INSERT OR UPDATE OF low_stock_threshold, is_active, track_finished_stock
  ON public.products
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_product_alert_from_item();

-- Backfill low-stock alerts for any existing low-stock items.
INSERT INTO public.low_stock_alerts (
  item_type,
  ingredient_id,
  status,
  current_quantity,
  threshold_quantity
)
SELECT
  'ingredient',
  i.id,
  'active',
  COALESCE(s.quantity_on_hand, 0),
  i.low_stock_threshold
  FROM public.ingredients i
  LEFT JOIN public.ingredient_stock s ON s.ingredient_id = i.id
 WHERE i.is_active = true
   AND i.low_stock_threshold > 0
   AND COALESCE(s.quantity_on_hand, 0) <= i.low_stock_threshold
ON CONFLICT DO NOTHING;

INSERT INTO public.low_stock_alerts (
  item_type,
  product_id,
  status,
  current_quantity,
  threshold_quantity
)
SELECT
  'product',
  p.id,
  'active',
  COALESCE(s.quantity_on_hand, 0),
  p.low_stock_threshold
  FROM public.products p
  LEFT JOIN public.product_stock s ON s.product_id = p.id
 WHERE p.is_active = true
   AND p.track_finished_stock = true
   AND p.low_stock_threshold > 0
   AND COALESCE(s.quantity_on_hand, 0) <= p.low_stock_threshold
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- 6. Transactional stock RPCs (receiving, adjustment/waste, reversal)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.record_stock_receiving(
  p_ingredient_id UUID,
  p_quantity NUMERIC,
  p_unit TEXT,
  p_supplier_name TEXT,
  p_total_cost_etb NUMERIC,
  p_received_at TIMESTAMPTZ,
  p_delivery_reference TEXT,
  p_is_partial_delivery BOOLEAN,
  p_notes TEXT,
  p_idempotency_key TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_ingredient public.ingredients%ROWTYPE;
  v_existing_receipt public.stock_receipts%ROWTYPE;
  v_balance NUMERIC(12, 3);
  v_base_qty NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
  v_unit TEXT;
  v_unit_cost NUMERIC(12, 4);
  v_new_avg_cost NUMERIC(12, 4);
  v_receipt_id UUID;
  v_movement_id UUID;
  v_received_at TIMESTAMPTZ;
  v_reason TEXT;
  v_idempotency TEXT;
BEGIN
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Received quantity must be greater than zero.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_total_cost_etb IS NOT NULL AND p_total_cost_etb < 0 THEN
    RAISE EXCEPTION 'Purchase cost cannot be negative.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can receive stock.'
      USING ERRCODE = 'P0001';
  END IF;

  v_idempotency := NULLIF(btrim(p_idempotency_key), '');

  IF v_idempotency IS NOT NULL THEN
    SELECT * INTO v_existing_receipt
      FROM public.stock_receipts
     WHERE idempotency_key = v_idempotency;
    IF FOUND THEN
      SELECT quantity_on_hand INTO v_balance
        FROM public.ingredient_stock
       WHERE ingredient_id = v_existing_receipt.ingredient_id;
      RETURN jsonb_build_object(
        'receiptId', v_existing_receipt.id,
        'ingredientId', v_existing_receipt.ingredient_id,
        'quantityOnHand', COALESCE(v_balance, 0),
        'replayed', true
      );
    END IF;
  END IF;

  SELECT * INTO v_ingredient
    FROM public.ingredients
   WHERE id = p_ingredient_id
     FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ingredient not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF NOT v_ingredient.is_active THEN
    RAISE EXCEPTION 'Cannot receive stock for an inactive ingredient.'
      USING ERRCODE = 'P0001';
  END IF;

  v_unit := COALESCE(
    NULLIF(btrim(p_unit), ''),
    v_ingredient.unit_of_measure
  );
  v_unit := public.normalize_inventory_unit(v_unit);
  v_base_qty := public.convert_inventory_quantity(
    p_quantity,
    v_unit,
    v_ingredient.unit_of_measure
  );

  IF v_base_qty <= 0 THEN
    RAISE EXCEPTION 'Converted receiving quantity is too small for the stock base unit.'
      USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.ingredient_stock (ingredient_id)
  VALUES (p_ingredient_id)
  ON CONFLICT (ingredient_id) DO NOTHING;

  SELECT quantity_on_hand INTO v_balance
    FROM public.ingredient_stock
   WHERE ingredient_id = p_ingredient_id
   FOR UPDATE;

  v_after := v_balance + v_base_qty;

  IF p_total_cost_etb IS NOT NULL THEN
    v_unit_cost := round((p_total_cost_etb / v_base_qty)::numeric, 4);
    IF v_ingredient.average_unit_cost_etb IS NOT NULL AND v_balance > 0 THEN
      v_new_avg_cost := round(
        (
          (v_balance * v_ingredient.average_unit_cost_etb + p_total_cost_etb)
          / v_after
        )::numeric,
        4
      );
    ELSE
      v_new_avg_cost := v_unit_cost;
    END IF;

    UPDATE public.ingredients
       SET latest_unit_cost_etb = round(v_unit_cost, 2),
           average_unit_cost_etb = v_new_avg_cost
     WHERE id = p_ingredient_id;
  ELSE
    v_unit_cost := NULL;
  END IF;

  UPDATE public.ingredient_stock
     SET quantity_on_hand = v_after
   WHERE ingredient_id = p_ingredient_id;

  v_received_at := COALESCE(p_received_at, now());

  INSERT INTO public.stock_receipts (
    ingredient_id,
    quantity_received,
    unit_of_measure,
    base_quantity,
    ingredient_unit,
    supplier_name,
    total_cost_etb,
    unit_cost_etb,
    received_at,
    delivery_reference,
    is_partial_delivery,
    notes,
    idempotency_key,
    received_by
  ) VALUES (
    p_ingredient_id,
    round(p_quantity, 3),
    v_unit,
    v_base_qty,
    v_ingredient.unit_of_measure,
    NULLIF(btrim(p_supplier_name), ''),
    p_total_cost_etb,
    v_unit_cost,
    v_received_at,
    NULLIF(btrim(p_delivery_reference), ''),
    COALESCE(p_is_partial_delivery, false),
    NULLIF(btrim(p_notes), ''),
    v_idempotency,
    p_actor_id
  )
  RETURNING id INTO v_receipt_id;

  v_reason := NULLIF(btrim(p_notes), '');
  IF v_reason IS NULL AND NULLIF(btrim(p_supplier_name), '') IS NOT NULL THEN
    v_reason := 'Received from ' || btrim(p_supplier_name);
  END IF;

  INSERT INTO public.stock_movements (
    ingredient_id,
    movement_type,
    quantity_delta,
    previous_balance,
    balance_after,
    unit_of_measure,
    input_quantity,
    input_unit,
    unit_cost_etb,
    total_cost_etb,
    reference_type,
    reference_id,
    reason,
    idempotency_key,
    recorded_by
  ) VALUES (
    p_ingredient_id,
    'purchase_in',
    v_base_qty,
    v_balance,
    v_after,
    v_ingredient.unit_of_measure,
    round(p_quantity, 3),
    v_unit,
    v_unit_cost,
    p_total_cost_etb,
    'stock_receipt',
    v_receipt_id,
    v_reason,
    v_idempotency,
    p_actor_id
  )
  RETURNING id INTO v_movement_id;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'inventory.stock.received',
    'stock_receipt',
    v_receipt_id,
    jsonb_build_object(
      'ingredientId', p_ingredient_id,
      'movementId', v_movement_id,
      'quantityReceived', round(p_quantity, 3),
      'inputUnit', v_unit,
      'baseQuantity', v_base_qty,
      'stockUnit', v_ingredient.unit_of_measure,
      'supplierName', NULLIF(btrim(p_supplier_name), ''),
      'totalCostEtb', p_total_cost_etb,
      'isPartialDelivery', COALESCE(p_is_partial_delivery, false),
      'balanceAfter', v_after
    )
  );

  RETURN jsonb_build_object(
    'receiptId', v_receipt_id,
    'movementId', v_movement_id,
    'ingredientId', p_ingredient_id,
    'quantityOnHand', v_after,
    'replayed', false
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_inventory_adjustment(
  p_target_type TEXT,
  p_target_id UUID,
  p_mode TEXT,
  p_movement_type TEXT,
  p_quantity NUMERIC,
  p_unit TEXT,
  p_reason TEXT,
  p_idempotency_key TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_stock_unit TEXT;
  v_input_unit TEXT;
  v_converted NUMERIC(12, 3);
  v_balance NUMERIC(12, 3);
  v_delta NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
  v_category_department TEXT;
  v_track_finished_stock BOOLEAN;
  v_existing public.stock_movements%ROWTYPE;
  v_movement_id UUID;
  v_idempotency TEXT;
BEGIN
  IF p_target_type NOT IN ('ingredient', 'product') THEN
    RAISE EXCEPTION 'Target type must be ingredient or product.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_mode NOT IN ('set', 'delta') THEN
    RAISE EXCEPTION 'Adjustment mode must be set or delta.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_movement_type NOT IN ('adjustment', 'wastage') THEN
    RAISE EXCEPTION 'Movement type must be adjustment or wastage.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_reason IS NULL OR char_length(btrim(p_reason)) = 0 THEN
    RAISE EXCEPTION 'A reason is required for stock adjustments and wastage.'
      USING ERRCODE = 'P0001';
  END IF;
  IF p_quantity IS NULL THEN
    RAISE EXCEPTION 'Quantity is required.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can record inventory adjustments or waste.'
      USING ERRCODE = 'P0001';
  END IF;

  v_idempotency := NULLIF(btrim(p_idempotency_key), '');
  IF v_idempotency IS NOT NULL THEN
    SELECT * INTO v_existing
      FROM public.stock_movements
     WHERE movement_type = p_movement_type
       AND idempotency_key = v_idempotency;
    IF FOUND THEN
      IF p_target_type = 'ingredient' THEN
        SELECT COALESCE(quantity_on_hand, 0) INTO v_balance
          FROM public.ingredient_stock
         WHERE ingredient_id = p_target_id;
      ELSE
        SELECT COALESCE(quantity_on_hand, 0) INTO v_balance
          FROM public.product_stock
         WHERE product_id = p_target_id;
      END IF;

      RETURN jsonb_build_object(
        'movementId', v_existing.id,
        'targetType', p_target_type,
        'targetId', p_target_id,
        'quantityOnHand', COALESCE(v_balance, 0),
        'changed', true,
        'replayed', true
      );
    END IF;
  END IF;

  IF p_target_type = 'ingredient' THEN
    SELECT unit_of_measure INTO v_stock_unit
      FROM public.ingredients
     WHERE id = p_target_id
       FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Ingredient not found.'
        USING ERRCODE = 'P0002';
    END IF;

    INSERT INTO public.ingredient_stock (ingredient_id)
    VALUES (p_target_id)
    ON CONFLICT (ingredient_id) DO NOTHING;

    SELECT quantity_on_hand INTO v_balance
      FROM public.ingredient_stock
     WHERE ingredient_id = p_target_id
     FOR UPDATE;
  ELSE
    SELECT c.department, p.track_finished_stock, p.unit_of_measure
      INTO v_category_department, v_track_finished_stock, v_stock_unit
      FROM public.products p
      JOIN public.categories c ON c.id = p.category_id
     WHERE p.id = p_target_id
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
    VALUES (p_target_id)
    ON CONFLICT (product_id) DO NOTHING;

    SELECT quantity_on_hand INTO v_balance
      FROM public.product_stock
     WHERE product_id = p_target_id
     FOR UPDATE;
  END IF;

  v_input_unit := COALESCE(NULLIF(btrim(p_unit), ''), v_stock_unit);
  v_input_unit := public.normalize_inventory_unit(v_input_unit);

  IF p_movement_type = 'wastage' THEN
    IF p_mode <> 'delta' OR p_quantity <= 0 THEN
      RAISE EXCEPTION 'Wastage must specify a positive delta quantity to deduct.'
        USING ERRCODE = 'P0001';
    END IF;
    v_converted := public.convert_inventory_quantity(
      p_quantity,
      v_input_unit,
      v_stock_unit
    );
    IF v_converted <= 0 THEN
      RAISE EXCEPTION 'Converted wastage quantity is too small for the stock base unit.'
        USING ERRCODE = 'P0001';
    END IF;
    v_delta := -v_converted;
    v_after := v_balance + v_delta;
  ELSIF p_mode = 'set' THEN
    IF p_quantity < 0 THEN
      RAISE EXCEPTION 'Adjusted quantity cannot be negative.'
        USING ERRCODE = 'P0001';
    END IF;
    v_converted := public.convert_inventory_quantity(
      p_quantity,
      v_input_unit,
      v_stock_unit
    );
    v_after := v_converted;
    v_delta := v_after - v_balance;
    IF v_delta = 0 THEN
      RETURN jsonb_build_object(
        'movementId', NULL,
        'targetType', p_target_type,
        'targetId', p_target_id,
        'quantityOnHand', v_balance,
        'changed', false,
        'replayed', false
      );
    END IF;
  ELSE
    IF p_quantity = 0 THEN
      RAISE EXCEPTION 'Adjustment delta cannot be zero.'
        USING ERRCODE = 'P0001';
    END IF;
    v_converted := public.convert_inventory_quantity(
      abs(p_quantity),
      v_input_unit,
      v_stock_unit
    );
    IF v_converted <= 0 THEN
      RAISE EXCEPTION 'Converted adjustment quantity is too small for the stock base unit.'
        USING ERRCODE = 'P0001';
    END IF;
    v_delta := CASE WHEN p_quantity < 0 THEN -v_converted ELSE v_converted END;
    v_after := v_balance + v_delta;
  END IF;

  IF v_after < 0 THEN
    RAISE EXCEPTION 'Insufficient stock: resulting balance cannot be negative.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_target_type = 'ingredient' THEN
    UPDATE public.ingredient_stock
       SET quantity_on_hand = v_after
     WHERE ingredient_id = p_target_id;
  ELSE
    UPDATE public.product_stock
       SET quantity_on_hand = v_after
     WHERE product_id = p_target_id;
  END IF;

  INSERT INTO public.stock_movements (
    ingredient_id,
    product_id,
    movement_type,
    quantity_delta,
    previous_balance,
    balance_after,
    unit_of_measure,
    input_quantity,
    input_unit,
    reference_type,
    reason,
    idempotency_key,
    recorded_by
  ) VALUES (
    CASE WHEN p_target_type = 'ingredient' THEN p_target_id ELSE NULL END,
    CASE WHEN p_target_type = 'product' THEN p_target_id ELSE NULL END,
    p_movement_type,
    v_delta,
    v_balance,
    v_after,
    v_stock_unit,
    round(p_quantity, 3),
    v_input_unit,
    CASE
      WHEN p_movement_type = 'wastage' THEN 'manual_wastage'
      ELSE 'manual_adjustment'
    END,
    btrim(p_reason),
    v_idempotency,
    p_actor_id
  )
  RETURNING id INTO v_movement_id;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    CASE
      WHEN p_movement_type = 'wastage' THEN 'inventory.' || p_target_type || '.wastage_recorded'
      ELSE 'inventory.' || p_target_type || '.adjusted'
    END,
    p_target_type,
    p_target_id,
    jsonb_build_object(
      'movementId', v_movement_id,
      'movementType', p_movement_type,
      'mode', p_mode,
      'delta', v_delta,
      'previousBalance', v_balance,
      'balanceAfter', v_after,
      'unit', v_stock_unit,
      'reason', btrim(p_reason)
    )
  );

  RETURN jsonb_build_object(
    'movementId', v_movement_id,
    'targetType', p_target_type,
    'targetId', p_target_id,
    'quantityOnHand', v_after,
    'changed', true,
    'replayed', false
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.reverse_stock_movement(
  p_movement_id UUID,
  p_reason TEXT,
  p_idempotency_key TEXT,
  p_actor_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_target public.stock_movements%ROWTYPE;
  v_existing public.stock_movements%ROWTYPE;
  v_balance NUMERIC(12, 3);
  v_delta NUMERIC(12, 3);
  v_after NUMERIC(12, 3);
  v_reversal_id UUID;
  v_idempotency TEXT;
BEGIN
  IF p_reason IS NULL OR char_length(btrim(p_reason)) = 0 THEN
    RAISE EXCEPTION 'A reason is required to reverse a stock movement.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_actor FROM public.users
   WHERE id = p_actor_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Actor account not found or inactive.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_actor.role <> 'admin' THEN
    RAISE EXCEPTION 'Only an administrator can reverse a stock movement.'
      USING ERRCODE = 'P0001';
  END IF;

  v_idempotency := NULLIF(btrim(p_idempotency_key), '');
  IF v_idempotency IS NOT NULL THEN
    SELECT * INTO v_existing
      FROM public.stock_movements
     WHERE movement_type = 'reversal'
       AND idempotency_key = v_idempotency;
    IF FOUND THEN
      IF v_existing.ingredient_id IS NOT NULL THEN
        SELECT COALESCE(quantity_on_hand, 0) INTO v_balance
          FROM public.ingredient_stock
         WHERE ingredient_id = v_existing.ingredient_id;
      ELSE
        SELECT COALESCE(quantity_on_hand, 0) INTO v_balance
          FROM public.product_stock
         WHERE product_id = v_existing.product_id;
      END IF;

      RETURN jsonb_build_object(
        'movementId', v_existing.id,
        'reversedMovementId', v_existing.related_movement_id,
        'targetType', CASE WHEN v_existing.ingredient_id IS NOT NULL THEN 'ingredient' ELSE 'product' END,
        'targetId', COALESCE(v_existing.ingredient_id, v_existing.product_id),
        'quantityOnHand', COALESCE(v_balance, 0),
        'replayed', true
      );
    END IF;
  END IF;

  SELECT * INTO v_target
    FROM public.stock_movements
   WHERE id = p_movement_id
     FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Stock movement not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_target.movement_type = 'reversal' THEN
    RAISE EXCEPTION 'A reversal movement cannot be reversed.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_target.movement_type NOT IN ('purchase_in', 'wastage', 'adjustment') THEN
    RAISE EXCEPTION 'Only manual stock movements (receiving, adjustment, or wastage) can be reversed.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_existing
    FROM public.stock_movements
   WHERE movement_type = 'reversal'
     AND related_movement_id = p_movement_id;
  IF FOUND THEN
    RAISE EXCEPTION 'This stock movement has already been reversed.'
      USING ERRCODE = 'P0001';
  END IF;

  v_delta := -v_target.quantity_delta;

  IF v_target.ingredient_id IS NOT NULL THEN
    INSERT INTO public.ingredient_stock (ingredient_id)
    VALUES (v_target.ingredient_id)
    ON CONFLICT (ingredient_id) DO NOTHING;

    SELECT quantity_on_hand INTO v_balance
      FROM public.ingredient_stock
     WHERE ingredient_id = v_target.ingredient_id
     FOR UPDATE;

    v_after := v_balance + v_delta;
    IF v_after < 0 THEN
      RAISE EXCEPTION 'Cannot reverse movement because resulting stock balance would become negative.'
        USING ERRCODE = 'P0001';
    END IF;

    UPDATE public.ingredient_stock
       SET quantity_on_hand = v_after
     WHERE ingredient_id = v_target.ingredient_id;
  ELSE
    INSERT INTO public.product_stock (product_id)
    VALUES (v_target.product_id)
    ON CONFLICT (product_id) DO NOTHING;

    SELECT quantity_on_hand INTO v_balance
      FROM public.product_stock
     WHERE product_id = v_target.product_id
     FOR UPDATE;

    v_after := v_balance + v_delta;
    IF v_after < 0 THEN
      RAISE EXCEPTION 'Cannot reverse movement because resulting finished stock balance would become negative.'
        USING ERRCODE = 'P0001';
    END IF;

    UPDATE public.product_stock
       SET quantity_on_hand = v_after
     WHERE product_id = v_target.product_id;
  END IF;

  INSERT INTO public.stock_movements (
    ingredient_id,
    product_id,
    movement_type,
    quantity_delta,
    previous_balance,
    balance_after,
    unit_of_measure,
    input_quantity,
    input_unit,
    reference_type,
    reference_id,
    related_movement_id,
    reason,
    idempotency_key,
    recorded_by
  ) VALUES (
    v_target.ingredient_id,
    v_target.product_id,
    'reversal',
    v_delta,
    v_balance,
    v_after,
    v_target.unit_of_measure,
    v_delta,
    v_target.unit_of_measure,
    'stock_movement_reversal',
    p_movement_id,
    p_movement_id,
    btrim(p_reason),
    v_idempotency,
    p_actor_id
  )
  RETURNING id INTO v_reversal_id;

  INSERT INTO public.audit_logs (
    actor_id, actor_role, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_id,
    v_actor.role,
    'inventory.movement.reversed',
    'stock_movement',
    v_reversal_id,
    jsonb_build_object(
      'reversedMovementId', p_movement_id,
      'ingredientId', v_target.ingredient_id,
      'productId', v_target.product_id,
      'delta', v_delta,
      'previousBalance', v_balance,
      'balanceAfter', v_after,
      'reason', btrim(p_reason)
    )
  );

  RETURN jsonb_build_object(
    'movementId', v_reversal_id,
    'reversedMovementId', p_movement_id,
    'targetType', CASE WHEN v_target.ingredient_id IS NOT NULL THEN 'ingredient' ELSE 'product' END,
    'targetId', COALESCE(v_target.ingredient_id, v_target.product_id),
    'quantityOnHand', v_after,
    'replayed', false
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Recipe integration: allow recipes for both bakery and drinks products,
--    matching each ingredient's department_scope to the product department.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_recipe_version(
  p_recipe_id UUID,
  p_notes TEXT,
  p_items JSONB,
  p_actor_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_product_department TEXT;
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

  SELECT c.department
    INTO v_product_department
    FROM public.recipes r
    JOIN public.products p ON p.id = r.product_id
    JOIN public.categories c ON c.id = p.category_id
   WHERE r.id = p_recipe_id
     FOR UPDATE OF r;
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
        OR (
          i.department_scope <> 'shared'
          AND i.department_scope <> v_product_department
        )
  ) THEN
    RAISE EXCEPTION 'Recipe ingredients must be active and compatible with the product department.'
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
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.users%ROWTYPE;
  v_version public.recipe_versions%ROWTYPE;
  v_product_department TEXT;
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

  SELECT rv.*
    INTO v_version
    FROM public.recipe_versions rv
   WHERE rv.id = p_version_id
     FOR UPDATE;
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

  SELECT c.department
    INTO v_product_department
    FROM public.recipes r
    JOIN public.products p ON p.id = r.product_id
    JOIN public.categories c ON c.id = p.category_id
   WHERE r.id = v_version.recipe_id;

  IF EXISTS (
    SELECT 1
      FROM jsonb_array_elements(p_items) AS item
      LEFT JOIN public.ingredients i
        ON i.id = (item->>'ingredientId')::uuid
     WHERE i.id IS NULL
        OR NOT i.is_active
        OR (
          i.department_scope <> 'shared'
          AND i.department_scope <> v_product_department
        )
  ) THEN
    RAISE EXCEPTION 'Recipe ingredients must be active and compatible with the product department.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.recipe_versions
     SET notes = NULLIF(btrim(p_notes), '')
   WHERE id = p_version_id;

  DELETE FROM public.recipe_items
   WHERE recipe_version_id = p_version_id;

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
    jsonb_build_object(
      'recipeId', v_version.recipe_id,
      'versionNumber', v_version.version_number,
      'itemCount', jsonb_array_length(p_items)
    )
  );

  RETURN p_version_id;
END;
$$;

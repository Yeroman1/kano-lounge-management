-- Migration 0005: Ingredients, Stock Balances, Bakery Production, and Immutable Stock Movements

CREATE TABLE public.ingredients (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL UNIQUE CHECK (char_length(btrim(name)) > 0),
  department_scope TEXT NOT NULL CHECK (department_scope IN ('bakery', 'drinks', 'shared')),
  unit_of_measure TEXT NOT NULL CHECK (char_length(btrim(unit_of_measure)) > 0),
  low_stock_threshold NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (low_stock_threshold >= 0),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_ingredients_scope_active
  ON public.ingredients (department_scope, is_active);

CREATE INDEX idx_ingredients_created_by
  ON public.ingredients (created_by);

CREATE TRIGGER trg_ingredients_updated_at
  BEFORE UPDATE ON public.ingredients
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.ingredient_stock (
  ingredient_id UUID PRIMARY KEY REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  quantity_on_hand NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (quantity_on_hand >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_ingredient_stock_updated_at
  BEFORE UPDATE ON public.ingredient_stock
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.product_stock (
  product_id UUID PRIMARY KEY REFERENCES public.products(id) ON DELETE RESTRICT,
  quantity_on_hand NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (quantity_on_hand >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_product_stock_updated_at
  BEFORE UPDATE ON public.product_stock
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE SEQUENCE IF NOT EXISTS public.production_batch_seq START 1;

CREATE TABLE public.production_batches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_code TEXT NOT NULL UNIQUE DEFAULT (
    'BATCH-' || lpad(nextval('public.production_batch_seq')::text, 6, '0')
  ),
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  baker_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  planned_quantity NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (planned_quantity >= 0),
  actual_quantity NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (actual_quantity >= 0),
  wastage_quantity NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (wastage_quantity >= 0),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'completed', 'cancelled')),
  notes TEXT,
  produced_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_production_batches_product_produced
  ON public.production_batches (product_id, produced_at DESC);

CREATE INDEX idx_production_batches_baker_produced
  ON public.production_batches (baker_id, produced_at DESC);

CREATE INDEX idx_production_batches_status
  ON public.production_batches (status);

CREATE TRIGGER trg_production_batches_updated_at
  BEFORE UPDATE ON public.production_batches
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.production_consumptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id UUID NOT NULL REFERENCES public.production_batches(id) ON DELETE CASCADE,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  quantity_used NUMERIC(12, 3) NOT NULL CHECK (quantity_used > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_production_consumption_batch_ingredient UNIQUE (batch_id, ingredient_id)
);

CREATE INDEX idx_production_consumptions_ingredient
  ON public.production_consumptions (ingredient_id);

CREATE TABLE public.stock_movements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID REFERENCES public.products(id) ON DELETE RESTRICT,
  ingredient_id UUID REFERENCES public.ingredients(id) ON DELETE RESTRICT,
  movement_type TEXT NOT NULL CHECK (
    movement_type IN (
      'purchase_in',
      'production_in',
      'ingredient_consume',
      'sale_issue',
      'wastage',
      'adjustment'
    )
  ),
  quantity_delta NUMERIC(12, 3) NOT NULL CHECK (quantity_delta <> 0),
  balance_after NUMERIC(12, 3) NOT NULL CHECK (balance_after >= 0),
  reference_type TEXT,
  reference_id UUID,
  reason TEXT,
  recorded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_stock_movements_single_target CHECK (
    (product_id IS NOT NULL AND ingredient_id IS NULL)
    OR (product_id IS NULL AND ingredient_id IS NOT NULL)
  ),
  CONSTRAINT chk_stock_movements_reason_required CHECK (
    movement_type NOT IN ('wastage', 'adjustment')
    OR (reason IS NOT NULL AND char_length(btrim(reason)) > 0)
  )
);

CREATE INDEX idx_stock_movements_product_created
  ON public.stock_movements (product_id, created_at DESC)
  WHERE product_id IS NOT NULL;

CREATE INDEX idx_stock_movements_ingredient_created
  ON public.stock_movements (ingredient_id, created_at DESC)
  WHERE ingredient_id IS NOT NULL;

CREATE INDEX idx_stock_movements_recorded_by
  ON public.stock_movements (recorded_by);

CREATE INDEX idx_stock_movements_reference
  ON public.stock_movements (reference_type, reference_id)
  WHERE reference_id IS NOT NULL;

CREATE TRIGGER trg_stock_movements_immutable
  BEFORE UPDATE OR DELETE ON public.stock_movements
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

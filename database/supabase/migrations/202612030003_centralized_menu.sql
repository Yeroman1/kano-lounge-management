-- Migration 0003: Centralized Admin-Managed Menu (Categories & Products)
-- Single source of truth referenced by orders, production, inventory, and reporting.

CREATE TABLE public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL UNIQUE CHECK (char_length(btrim(name)) > 0),
  department TEXT NOT NULL CHECK (department IN ('bakery', 'drinks')),
  description TEXT,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_categories_dept_active
  ON public.categories (department, is_active, sort_order);

CREATE INDEX idx_categories_created_by
  ON public.categories (created_by);

CREATE TRIGGER trg_categories_updated_at
  BEFORE UPDATE ON public.categories
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID NOT NULL REFERENCES public.categories(id) ON DELETE RESTRICT,
  sku TEXT UNIQUE,
  name TEXT NOT NULL UNIQUE CHECK (char_length(btrim(name)) > 0),
  description TEXT,
  unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
  currency TEXT NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB'),
  unit_of_measure TEXT NOT NULL DEFAULT 'unit' CHECK (char_length(btrim(unit_of_measure)) > 0),
  track_finished_stock BOOLEAN NOT NULL DEFAULT false,
  low_stock_threshold NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (low_stock_threshold >= 0),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_products_category_active
  ON public.products (category_id, is_active);

CREATE INDEX idx_products_active_name
  ON public.products (name)
  WHERE is_active = true;

CREATE INDEX idx_products_created_by
  ON public.products (created_by);

CREATE TRIGGER trg_products_updated_at
  BEFORE UPDATE ON public.products
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

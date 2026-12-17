-- Migration 0004: Customer Orders, Department Fulfillment Splitting, and Snapshot Order Items

CREATE SEQUENCE IF NOT EXISTS public.order_number_seq START 1;

CREATE TABLE public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number TEXT NOT NULL UNIQUE DEFAULT (
    'ORD-' || lpad(nextval('public.order_number_seq')::text, 6, '0')
  ),
  waiter_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  table_reference TEXT,
  notes TEXT,
  status TEXT NOT NULL DEFAULT 'open' CHECK (
    status IN ('open', 'in_progress', 'ready', 'collected', 'served', 'cancelled')
  ),
  total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  currency TEXT NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  served_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ
);

CREATE INDEX idx_orders_waiter_created
  ON public.orders (waiter_id, created_at DESC);

CREATE INDEX idx_orders_status_created
  ON public.orders (status, created_at DESC);

CREATE TRIGGER trg_orders_updated_at
  BEFORE UPDATE ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.order_fulfillments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  department TEXT NOT NULL CHECK (department IN ('bakery', 'drinks')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'preparing', 'ready', 'issued', 'cancelled')
  ),
  handled_by UUID REFERENCES public.users(id) ON DELETE RESTRICT,
  issued_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_fulfillments_order_dept UNIQUE (order_id, department),
  CONSTRAINT uq_fulfillments_id_order_dept UNIQUE (id, order_id, department)
);

CREATE INDEX idx_fulfillments_dept_status_created
  ON public.order_fulfillments (department, status, created_at);

CREATE INDEX idx_fulfillments_order_id
  ON public.order_fulfillments (order_id);

CREATE INDEX idx_fulfillments_handled_by
  ON public.order_fulfillments (handled_by)
  WHERE handled_by IS NOT NULL;

CREATE TRIGGER trg_order_fulfillments_updated_at
  BEFORE UPDATE ON public.order_fulfillments
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  fulfillment_id UUID NOT NULL,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  product_name_snapshot TEXT NOT NULL CHECK (char_length(btrim(product_name_snapshot)) > 0),
  category_name_snapshot TEXT NOT NULL CHECK (char_length(btrim(category_name_snapshot)) > 0),
  department_snapshot TEXT NOT NULL CHECK (department_snapshot IN ('bakery', 'drinks')),
  unit_of_measure_snapshot TEXT NOT NULL CHECK (char_length(btrim(unit_of_measure_snapshot)) > 0),
  unit_price_snapshot NUMERIC(12, 2) NOT NULL CHECK (unit_price_snapshot >= 0),
  quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
  line_total NUMERIC(12, 2) NOT NULL CHECK (
    line_total >= 0 AND line_total = ROUND(unit_price_snapshot * quantity, 2)
  ),
  item_status TEXT NOT NULL DEFAULT 'pending' CHECK (
    item_status IN ('pending', 'preparing', 'ready', 'issued', 'cancelled')
  ),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT fk_order_items_fulfillment_match
    FOREIGN KEY (fulfillment_id, order_id, department_snapshot)
    REFERENCES public.order_fulfillments(id, order_id, department)
    ON DELETE CASCADE
);

CREATE INDEX idx_order_items_order_id
  ON public.order_items (order_id);

CREATE INDEX idx_order_items_fulfillment_id
  ON public.order_items (fulfillment_id);

CREATE INDEX idx_order_items_product_id
  ON public.order_items (product_id);

CREATE TRIGGER trg_order_items_updated_at
  BEFORE UPDATE ON public.order_items
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Migration 0007: Row Level Security (RLS) Policies & Least-Privilege Grants
-- All write operations on operational, financial, stock, menu, and user tables
-- are funneled through the Express.js backend (service_role) inside ACID transactions.

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;

-- Enable RLS on all public tables
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_fulfillments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ingredients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ingredient_stock ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.product_stock ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.production_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.production_consumptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.waiter_ledger_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- 1. public.users: admin sees all; active staff see only their own profile; no client writes.
CREATE POLICY users_select_admin_or_self
  ON public.users
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      id = (SELECT auth.uid())
      AND (SELECT private.current_active_role()) IS NOT NULL
    )
  );

-- 2. public.categories & public.products: admin sees all; other active roles see active items.
CREATE POLICY categories_select_active_staff
  ON public.categories
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) IS NOT NULL
      AND is_active = true
    )
  );

CREATE POLICY products_select_active_staff
  ON public.products
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) IS NOT NULL
      AND is_active = true
    )
  );

-- 3. public.orders: admin sees all; waiter sees own orders; cashiers see orders containing their dept.
CREATE POLICY orders_select_by_role
  ON public.orders
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'waiter'
      AND waiter_id = (SELECT auth.uid())
    )
    OR (
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND EXISTS (
        SELECT 1
        FROM public.order_fulfillments f
        WHERE f.order_id = orders.id
          AND f.department = 'bakery'
      )
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND EXISTS (
        SELECT 1
        FROM public.order_fulfillments f
        WHERE f.order_id = orders.id
          AND f.department = 'drinks'
      )
    )
  );

-- 4. public.order_fulfillments: admin sees all; waiter sees own orders; cashiers see own dept.
CREATE POLICY fulfillments_select_by_role
  ON public.order_fulfillments
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND department = 'bakery'
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department = 'drinks'
    )
    OR (
      (SELECT private.current_active_role()) = 'waiter'
      AND EXISTS (
        SELECT 1
        FROM public.orders o
        WHERE o.id = order_fulfillments.order_id
          AND o.waiter_id = (SELECT auth.uid())
      )
    )
  );

-- 5. public.order_items: admin sees all; waiter sees own order items; cashiers see own dept items.
CREATE POLICY order_items_select_by_role
  ON public.order_items
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND department_snapshot = 'bakery'
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department_snapshot = 'drinks'
    )
    OR (
      (SELECT private.current_active_role()) = 'waiter'
      AND EXISTS (
        SELECT 1
        FROM public.orders o
        WHERE o.id = order_items.order_id
          AND o.waiter_id = (SELECT auth.uid())
      )
    )
  );

-- 6. Inventory & Production: scoped by operational relevance.
CREATE POLICY ingredients_select_by_role
  ON public.ingredients
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) IN ('baker', 'bakery_cashier')
      AND department_scope IN ('bakery', 'shared')
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department_scope IN ('drinks', 'shared')
    )
  );

CREATE POLICY ingredient_stock_select_by_role
  ON public.ingredient_stock
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR EXISTS (
      SELECT 1
      FROM public.ingredients i
      WHERE i.id = ingredient_stock.ingredient_id
        AND (
          ((SELECT private.current_active_role()) IN ('baker', 'bakery_cashier') AND i.department_scope IN ('bakery', 'shared'))
          OR ((SELECT private.current_active_role()) = 'drinks_cashier' AND i.department_scope IN ('drinks', 'shared'))
        )
    )
  );

CREATE POLICY product_stock_select_by_role
  ON public.product_stock
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker', 'bakery_cashier')
  );

CREATE POLICY production_batches_select_by_role
  ON public.production_batches
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker', 'bakery_cashier')
  );

CREATE POLICY production_consumptions_select_by_role
  ON public.production_consumptions
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

CREATE POLICY stock_movements_select_by_role
  ON public.stock_movements
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) IN ('baker', 'bakery_cashier')
      AND (
        product_id IS NOT NULL
        OR EXISTS (
          SELECT 1
          FROM public.ingredients i
          WHERE i.id = stock_movements.ingredient_id
            AND i.department_scope IN ('bakery', 'shared')
        )
      )
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND EXISTS (
        SELECT 1
        FROM public.ingredients i
        WHERE i.id = stock_movements.ingredient_id
          AND i.department_scope IN ('drinks', 'shared')
      )
    )
  );

-- 7. Waiter Financial Ledger: admin sees all; waiter sees only own ledger entries.
CREATE POLICY waiter_ledger_select_by_role
  ON public.waiter_ledger_entries
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'waiter'
      AND waiter_id = (SELECT auth.uid())
    )
  );

-- 8. Audit Logs: admin only.
CREATE POLICY audit_logs_select_admin_only
  ON public.audit_logs
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
  );

-- Enable Supabase Realtime change streams for live order, fulfillment, stock, and ledger views when publication exists.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.orders;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.order_fulfillments;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.order_items;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.product_stock;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.waiter_ledger_entries;
  END IF;
END;
$$;

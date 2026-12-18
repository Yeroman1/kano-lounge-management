-- Migration 0015: Phase 8 - RLS and visibility for department operations
--
-- Exposes issuance records and department-scoped ledger/inventory reads to the
-- bakery and drinks cashiers. All writes remain service-role only through the
-- Express API; clients only receive SELECT access scoped by active role.

-- ---------------------------------------------------------------------------
-- 1. New issuance tables: enable RLS and grant read-only access to clients
-- ---------------------------------------------------------------------------

ALTER TABLE public.fulfillment_issues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fulfillment_issue_items ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.fulfillment_issues, public.fulfillment_issue_items FROM anon;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE
  ON public.fulfillment_issues, public.fulfillment_issue_items
  FROM authenticated;
GRANT SELECT ON public.fulfillment_issues, public.fulfillment_issue_items
  TO authenticated;
GRANT ALL ON public.fulfillment_issues, public.fulfillment_issue_items
  TO service_role;

-- Issuance headers: admin sees all; cashiers see their own department; waiters
-- see issuances tied to their own orders.
CREATE POLICY fulfillment_issues_select_by_role
  ON public.fulfillment_issues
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
      AND waiter_id = (SELECT auth.uid())
    )
  );

-- Issuance lines follow their header: admin all, cashier own department,
-- waiter own orders.
CREATE POLICY fulfillment_issue_items_select_by_role
  ON public.fulfillment_issue_items
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR EXISTS (
      SELECT 1
      FROM public.fulfillment_issues fi
      WHERE fi.id = fulfillment_issue_items.issue_id
        AND (
          (
            (SELECT private.current_active_role()) = 'bakery_cashier'
            AND fi.department = 'bakery'
          )
          OR (
            (SELECT private.current_active_role()) = 'drinks_cashier'
            AND fi.department = 'drinks'
          )
          OR (
            (SELECT private.current_active_role()) = 'waiter'
            AND fi.waiter_id = (SELECT auth.uid())
          )
        )
    )
  );

-- ---------------------------------------------------------------------------
-- 2. Waiter ledger: cashiers may read issuance debits for their department
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS waiter_ledger_select_department_cashier
  ON public.waiter_ledger_entries;

CREATE POLICY waiter_ledger_select_department_cashier
  ON public.waiter_ledger_entries
  FOR SELECT
  TO authenticated
  USING (
    (
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND department = 'bakery'
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department = 'drinks'
    )
  );

-- ---------------------------------------------------------------------------
-- 3. Ingredients and stock: drinks cashiers read drinks/shared ingredients.
--    (Phase 6 hardening had limited these reads to admin/baker.)
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS ingredients_select_by_role ON public.ingredients;

CREATE POLICY ingredients_select_by_role
  ON public.ingredients
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'baker'
      AND department_scope IN ('bakery', 'shared')
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department_scope IN ('drinks', 'shared')
    )
  );

DROP POLICY IF EXISTS ingredient_stock_select_by_role ON public.ingredient_stock;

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
          (
            (SELECT private.current_active_role()) = 'baker'
            AND i.department_scope IN ('bakery', 'shared')
          )
          OR (
            (SELECT private.current_active_role()) = 'drinks_cashier'
            AND i.department_scope IN ('drinks', 'shared')
          )
        )
    )
  );

-- Stock movements:
--   admin          -> all
--   baker          -> product movements + bakery/shared ingredient movements
--   bakery_cashier -> product movements only (finished stock)
--   drinks_cashier -> drinks/shared ingredient movements only
DROP POLICY IF EXISTS stock_movements_select_by_role ON public.stock_movements;

CREATE POLICY stock_movements_select_by_role
  ON public.stock_movements
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) = 'admin'
    OR (
      (SELECT private.current_active_role()) = 'baker'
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
      (SELECT private.current_active_role()) = 'bakery_cashier'
      AND product_id IS NOT NULL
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

-- ---------------------------------------------------------------------------
-- 4. Reassert service-role-only execution for department operations
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.issue_department_fulfillment(UUID, TEXT, UUID, TEXT, JSONB)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.issue_department_fulfillment(UUID, TEXT, UUID, TEXT, JSONB)
  TO service_role;

REVOKE ALL ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.advance_department_fulfillment(UUID, TEXT, UUID, TEXT)
  TO service_role;

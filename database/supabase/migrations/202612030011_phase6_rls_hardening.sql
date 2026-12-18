-- Migration 0011: Phase 6 - Tighten bakery RLS to match the API contract
--
-- The API restricts raw ingredient and production-batch reads to admin/baker.
-- Direct Supabase access must not be broader than that contract. Bakery cashiers
-- keep read access to finished product stock only.

-- ---------------------------------------------------------------------------
-- Ingredients: admin and baker (bakery/shared) only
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
  );

-- ---------------------------------------------------------------------------
-- Ingredient stock: admin and baker (bakery/shared) only
-- ---------------------------------------------------------------------------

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
        AND (SELECT private.current_active_role()) = 'baker'
        AND i.department_scope IN ('bakery', 'shared')
    )
  );

-- ---------------------------------------------------------------------------
-- Production batches: admin and baker only (cashiers read finished stock)
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS production_batches_select_by_role ON public.production_batches;

CREATE POLICY production_batches_select_by_role
  ON public.production_batches
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

-- ---------------------------------------------------------------------------
-- Production consumption: admin and baker only (reassert)
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS production_consumptions_select_by_role ON public.production_consumptions;

CREATE POLICY production_consumptions_select_by_role
  ON public.production_consumptions
  FOR SELECT
  TO authenticated
  USING (
    (SELECT private.current_active_role()) IN ('admin', 'baker')
  );

-- ---------------------------------------------------------------------------
-- Stock movements:
--   admin        -> all
--   baker        -> product movements + bakery/shared ingredient movements
--   bakery_cashier -> product movements only (finished stock)
-- ---------------------------------------------------------------------------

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
  );

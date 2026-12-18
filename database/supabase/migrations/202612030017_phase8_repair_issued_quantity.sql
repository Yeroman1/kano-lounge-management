-- Migration 0017: Repair the Phase 8 issued quantity column.
--
-- An early 0014 draft created order_items.issued_quantity as a nullable column
-- without a default. Migration 0014's ADD COLUMN IF NOT EXISTS therefore left
-- the legacy definition in place, causing NULL arithmetic during issuance.
-- This forward migration normalizes existing rows and restores the final
-- default, nullability, and check constraint.

UPDATE public.order_items
   SET issued_quantity = 0
 WHERE issued_quantity IS NULL;

ALTER TABLE public.order_items
  ALTER COLUMN issued_quantity SET DEFAULT 0;

ALTER TABLE public.order_items
  ALTER COLUMN issued_quantity SET NOT NULL;

ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS chk_order_items_issued_quantity;

ALTER TABLE public.order_items
  ADD CONSTRAINT chk_order_items_issued_quantity
  CHECK (issued_quantity >= 0 AND issued_quantity <= quantity);

-- Migration 0010: Phase 6 - Production batch product snapshots
--
-- Production history must remain accurate even when a central menu product is
-- renamed or its unit changes. Store the product identity used at batch creation
-- so historical batches do not silently rewrite themselves.
--
-- Additive and safe to run after 0009.

ALTER TABLE public.production_batches
  ADD COLUMN IF NOT EXISTS product_name_snapshot TEXT,
  ADD COLUMN IF NOT EXISTS product_unit_snapshot TEXT;

-- Backfill existing batches from the live product catalog.
UPDATE public.production_batches b
   SET product_name_snapshot = p.name,
       product_unit_snapshot = p.unit_of_measure
  FROM public.products p
 WHERE p.id = b.product_id
   AND (b.product_name_snapshot IS NULL OR b.product_unit_snapshot IS NULL);

CREATE OR REPLACE FUNCTION public.set_production_batch_snapshots()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_product public.products%ROWTYPE;
BEGIN
  IF NEW.product_name_snapshot IS NULL OR NEW.product_unit_snapshot IS NULL THEN
    SELECT * INTO v_product FROM public.products WHERE id = NEW.product_id;
    IF FOUND THEN
      NEW.product_name_snapshot := COALESCE(NEW.product_name_snapshot, v_product.name);
      NEW.product_unit_snapshot := COALESCE(NEW.product_unit_snapshot, v_product.unit_of_measure);
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_production_batches_snapshots ON public.production_batches;

CREATE TRIGGER trg_production_batches_snapshots
  BEFORE INSERT ON public.production_batches
  FOR EACH ROW
  EXECUTE FUNCTION public.set_production_batch_snapshots();

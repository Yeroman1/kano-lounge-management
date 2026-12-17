-- Migration 0008: Phase 5 Product Media, Availability, and Name Uniqueness
-- Additive only. Existing migrations 0001-0007 remain unchanged.

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS image_path TEXT,
  ADD COLUMN IF NOT EXISTS is_available BOOLEAN NOT NULL DEFAULT true;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'products_image_path_not_blank'
  ) THEN
    ALTER TABLE public.products
      ADD CONSTRAINT products_image_path_not_blank
      CHECK (image_path IS NULL OR char_length(btrim(image_path)) > 0);
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_products_active_available_name
  ON public.products (is_active, is_available, name);

-- Prevent case-insensitive duplicate category and product names.
CREATE UNIQUE INDEX IF NOT EXISTS uq_categories_name_ci
  ON public.categories (lower(btrim(name)));

CREATE UNIQUE INDEX IF NOT EXISTS uq_products_name_ci
  ON public.products (lower(btrim(name)));

-- Public-read product image bucket. All writes go through the Express API
-- using the service-role key; no authenticated/anon write policy exists.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'storage'
      AND table_name = 'buckets'
  ) THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES (
      'product-images',
      'product-images',
      true,
      5242880,
      ARRAY['image/jpeg', 'image/png', 'image/webp']
    )
    ON CONFLICT (id) DO UPDATE
      SET public = EXCLUDED.public,
          file_size_limit = EXCLUDED.file_size_limit,
          allowed_mime_types = EXCLUDED.allowed_mime_types;
  END IF;
END;
$$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'storage'
      AND table_name = 'objects'
  ) THEN
    IF NOT EXISTS (
      SELECT 1
      FROM pg_policies
      WHERE schemaname = 'storage'
        AND tablename = 'objects'
        AND policyname = 'product_images_public_read'
    ) THEN
      CREATE POLICY product_images_public_read
        ON storage.objects
        FOR SELECT
        TO anon, authenticated
        USING (bucket_id = 'product-images');
    END IF;
  END IF;
END;
$$;

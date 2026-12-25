-- Migration 0021: Phase 10 - Inventory Idempotency Integrity
--
-- Keeps the Phase 10 public RPC signatures intact while hardening idempotency
-- replay handling. Repeated keys are serialized per operation and must target
-- the same inventory item or movement as the original operation.

-- ---------------------------------------------------------------------------
-- 1. Preserve the original implementations as private internal functions
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF to_regprocedure(
    'public.record_stock_receiving_internal(uuid,numeric,text,text,numeric,timestamptz,text,boolean,text,text,uuid)'
  ) IS NULL THEN
    ALTER FUNCTION public.record_stock_receiving(
      UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
    ) RENAME TO record_stock_receiving_internal;
  END IF;
END;
$$;

DO $$
BEGIN
  IF to_regprocedure(
    'public.record_inventory_adjustment_internal(text,uuid,text,text,numeric,text,text,text,uuid)'
  ) IS NULL THEN
    ALTER FUNCTION public.record_inventory_adjustment(
      TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
    ) RENAME TO record_inventory_adjustment_internal;
  END IF;
END;
$$;

DO $$
BEGIN
  IF to_regprocedure(
    'public.reverse_stock_movement_internal(uuid,text,text,uuid)'
  ) IS NULL THEN
    ALTER FUNCTION public.reverse_stock_movement(
      UUID, TEXT, TEXT, UUID
    ) RENAME TO reverse_stock_movement_internal;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.record_stock_receiving_internal(
  UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.record_inventory_adjustment_internal(
  TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.reverse_stock_movement_internal(
  UUID, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. Hardened public wrappers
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
  v_key TEXT;
  v_existing public.stock_receipts%ROWTYPE;
BEGIN
  v_key := NULLIF(btrim(p_idempotency_key), '');

  IF v_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(
      hashtextextended('inventory_receiving:' || v_key, 0)
    );

    SELECT * INTO v_existing
      FROM public.stock_receipts
     WHERE idempotency_key = v_key;

    IF FOUND AND v_existing.ingredient_id <> p_ingredient_id THEN
      RAISE EXCEPTION 'Idempotency key conflict: already used for a different receiving operation.'
        USING ERRCODE = 'P0001';
    END IF;
  END IF;

  RETURN public.record_stock_receiving_internal(
    p_ingredient_id,
    p_quantity,
    p_unit,
    p_supplier_name,
    p_total_cost_etb,
    p_received_at,
    p_delivery_reference,
    p_is_partial_delivery,
    p_notes,
    v_key,
    p_actor_id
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
  v_key TEXT;
  v_existing public.stock_movements%ROWTYPE;
  v_result JSONB;
BEGIN
  v_key := NULLIF(btrim(p_idempotency_key), '');

  IF v_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(
      hashtextextended(
        'inventory_adjustment:' || COALESCE(p_movement_type, '') || ':' || v_key,
        0
      )
    );

    SELECT * INTO v_existing
      FROM public.stock_movements
     WHERE movement_type = p_movement_type
       AND idempotency_key = v_key;

    IF FOUND THEN
      IF p_target_type = 'ingredient' AND (
        v_existing.ingredient_id IS DISTINCT FROM p_target_id
        OR v_existing.product_id IS NOT NULL
      ) THEN
        RAISE EXCEPTION 'Idempotency key conflict: already used for a different inventory adjustment target.'
          USING ERRCODE = 'P0001';
      ELSIF p_target_type = 'product' AND (
        v_existing.product_id IS DISTINCT FROM p_target_id
        OR v_existing.ingredient_id IS NOT NULL
      ) THEN
        RAISE EXCEPTION 'Idempotency key conflict: already used for a different inventory adjustment target.'
          USING ERRCODE = 'P0001';
      END IF;
    END IF;
  END IF;

  v_result := public.record_inventory_adjustment_internal(
    p_target_type,
    p_target_id,
    p_mode,
    p_movement_type,
    p_quantity,
    p_unit,
    p_reason,
    v_key,
    p_actor_id
  );

  IF v_result ->> 'replayed' = 'true' THEN
    v_result := jsonb_set(v_result, '{changed}', 'false'::jsonb);
  END IF;

  RETURN v_result;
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
  v_key TEXT;
  v_existing public.stock_movements%ROWTYPE;
BEGIN
  v_key := NULLIF(btrim(p_idempotency_key), '');

  IF v_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(
      hashtextextended('inventory_reversal:' || v_key, 0)
    );

    SELECT * INTO v_existing
      FROM public.stock_movements
     WHERE movement_type = 'reversal'
       AND idempotency_key = v_key;

    IF FOUND AND v_existing.related_movement_id IS DISTINCT FROM p_movement_id THEN
      RAISE EXCEPTION 'Idempotency key conflict: already used for a different stock movement reversal.'
        USING ERRCODE = 'P0001';
    END IF;
  END IF;

  RETURN public.reverse_stock_movement_internal(
    p_movement_id,
    p_reason,
    v_key,
    p_actor_id
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Public wrapper grants (service_role only; Express backend calls these)
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public.record_stock_receiving(
  UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_stock_receiving(
  UUID, NUMERIC, TEXT, TEXT, NUMERIC, TIMESTAMPTZ, TEXT, BOOLEAN, TEXT, TEXT, UUID
) TO service_role;

REVOKE ALL ON FUNCTION public.record_inventory_adjustment(
  TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_inventory_adjustment(
  TEXT, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, TEXT, UUID
) TO service_role;

REVOKE ALL ON FUNCTION public.reverse_stock_movement(UUID, TEXT, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reverse_stock_movement(UUID, TEXT, TEXT, UUID)
  TO service_role;

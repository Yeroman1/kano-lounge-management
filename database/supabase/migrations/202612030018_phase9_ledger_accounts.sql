-- Migration 0018: Phase 9 - Waiter financial accounts and ledger reads
--
-- Phase 8 already posts one debit per department issuance via
-- public.issue_department_fulfillment. Phase 9 hardens that ledger, exposes
-- derived account balances, and adds read-only account views.
--
-- No settlement, credit, reversal, or adjustment HTTP workflow is introduced.
-- The constraints below make future audited entries safe when the business
-- decisions in OQ-01 and OQ-03 are confirmed.

-- ---------------------------------------------------------------------------
-- 1. Explicit source metadata (generated; no historical rows are rewritten)
-- ---------------------------------------------------------------------------

ALTER TABLE public.waiter_ledger_entries
  ADD COLUMN IF NOT EXISTS source_type TEXT
  GENERATED ALWAYS AS (
    CASE entry_type
      WHEN 'debit_issuance' THEN 'fulfillment_issue'
      WHEN 'credit_settlement' THEN 'settlement'
      WHEN 'reversal' THEN 'reversal'
      WHEN 'adjustment_debit' THEN 'adjustment'
      WHEN 'adjustment_credit' THEN 'adjustment'
    END
  ) STORED;

ALTER TABLE public.waiter_ledger_entries
  ADD COLUMN IF NOT EXISTS source_reference TEXT
  GENERATED ALWAYS AS (
    COALESCE(issue_id::TEXT, order_id::TEXT, related_entry_id::TEXT, id::TEXT)
  ) STORED;

-- ---------------------------------------------------------------------------
-- 2. Query indexes and single-reversal protection
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_waiter_ledger_waiter_dept_created
  ON public.waiter_ledger_entries (waiter_id, department, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_waiter_ledger_waiter_type_created
  ON public.waiter_ledger_entries (waiter_id, entry_type, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_waiter_ledger_created
  ON public.waiter_ledger_entries (created_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_waiter_ledger_reversal
  ON public.waiter_ledger_entries (related_entry_id)
  WHERE entry_type = 'reversal' AND related_entry_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 3. Ledger integrity validation
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.validate_waiter_ledger_entry()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_issue public.fulfillment_issues%ROWTYPE;
  v_original public.waiter_ledger_entries%ROWTYPE;
  v_waiter_role TEXT;
BEGIN
  SELECT role
    INTO v_waiter_role
    FROM public.users
   WHERE id = NEW.waiter_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Waiter account not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF NEW.entry_type = 'debit_issuance' THEN
    IF v_waiter_role <> 'waiter' THEN
      RAISE EXCEPTION 'Issuance debits require a waiter account.'
        USING ERRCODE = 'P0001';
    END IF;

    IF NEW.issue_id IS NULL THEN
      RAISE EXCEPTION 'Issuance debits require a source issue.'
        USING ERRCODE = 'P0001';
    END IF;

    SELECT *
      INTO v_issue
      FROM public.fulfillment_issues
     WHERE id = NEW.issue_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Source issue not found.'
        USING ERRCODE = 'P0002';
    END IF;

    IF v_issue.waiter_id <> NEW.waiter_id
       OR v_issue.order_id IS DISTINCT FROM NEW.order_id
       OR v_issue.fulfillment_id IS DISTINCT FROM NEW.fulfillment_id
       OR v_issue.department IS DISTINCT FROM NEW.department THEN
      RAISE EXCEPTION 'Issuance ledger entries must match their source issue.'
        USING ERRCODE = 'P0001';
    END IF;

    IF NEW.amount <> v_issue.total_amount THEN
      RAISE EXCEPTION 'Issuance ledger amount must match the source issue total.'
        USING ERRCODE = 'P0001';
    END IF;
  ELSIF NEW.entry_type = 'reversal' THEN
    IF NEW.related_entry_id IS NULL THEN
      RAISE EXCEPTION 'A reversal requires the original ledger entry.'
        USING ERRCODE = 'P0001';
    END IF;

    SELECT *
      INTO v_original
      FROM public.waiter_ledger_entries
     WHERE id = NEW.related_entry_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Original ledger entry not found.'
        USING ERRCODE = 'P0002';
    END IF;

    IF v_original.entry_type = 'reversal' THEN
      RAISE EXCEPTION 'A reversal cannot reverse another reversal.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_original.waiter_id <> NEW.waiter_id THEN
      RAISE EXCEPTION 'A reversal must use the original waiter account.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_original.amount <> NEW.amount THEN
      RAISE EXCEPTION 'A reversal must match the original amount.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_original.department IS DISTINCT FROM NEW.department THEN
      RAISE EXCEPTION 'A reversal must use the original department.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_original.direction = NEW.direction THEN
      RAISE EXCEPTION 'A reversal must use the opposite direction.'
        USING ERRCODE = 'P0001';
    END IF;

    IF NEW.reference_note IS NULL OR btrim(NEW.reference_note) = '' THEN
      RAISE EXCEPTION 'A reversal reason is required.'
        USING ERRCODE = 'P0001';
    END IF;
  ELSIF NEW.entry_type IN ('adjustment_debit', 'adjustment_credit') THEN
    IF NEW.reference_note IS NULL OR btrim(NEW.reference_note) = '' THEN
      RAISE EXCEPTION 'An adjustment reason is required.'
        USING ERRCODE = 'P0001';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_waiter_ledger_validate
  ON public.waiter_ledger_entries;

CREATE TRIGGER trg_waiter_ledger_validate
  BEFORE INSERT ON public.waiter_ledger_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_waiter_ledger_entry();

-- ---------------------------------------------------------------------------
-- 4. Account views (existing columns keep their order and types)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE VIEW public.waiter_account_balances
WITH (security_invoker = true)
AS
SELECT
  u.id AS waiter_id,
  u.full_name AS waiter_name,
  u.is_active,
  COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'debit'), 0.00)::NUMERIC(12, 2) AS total_debits_etb,
  COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'credit'), 0.00)::NUMERIC(12, 2) AS total_credits_etb,
  (
    COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'debit'), 0.00)
    - COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'credit'), 0.00)
  )::NUMERIC(12, 2) AS outstanding_balance_etb,
  MAX(e.created_at) AS last_entry_at,
  COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'bakery' AND e.direction = 'debit'), 0.00)::NUMERIC(12, 2) AS bakery_debits_etb,
  COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'bakery' AND e.direction = 'credit'), 0.00)::NUMERIC(12, 2) AS bakery_credits_etb,
  (
    COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'bakery' AND e.direction = 'debit'), 0.00)
    - COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'bakery' AND e.direction = 'credit'), 0.00)
  )::NUMERIC(12, 2) AS bakery_outstanding_etb,
  COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'drinks' AND e.direction = 'debit'), 0.00)::NUMERIC(12, 2) AS drinks_debits_etb,
  COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'drinks' AND e.direction = 'credit'), 0.00)::NUMERIC(12, 2) AS drinks_credits_etb,
  (
    COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'drinks' AND e.direction = 'debit'), 0.00)
    - COALESCE(SUM(e.amount) FILTER (WHERE e.department = 'drinks' AND e.direction = 'credit'), 0.00)
  )::NUMERIC(12, 2) AS drinks_outstanding_etb,
  COUNT(e.id)::INTEGER AS entry_count
FROM public.users u
LEFT JOIN public.waiter_ledger_entries e
  ON e.waiter_id = u.id
WHERE u.role = 'waiter'
GROUP BY u.id, u.full_name, u.is_active;

CREATE OR REPLACE VIEW public.waiter_account_totals
WITH (security_invoker = true)
AS
SELECT
  COUNT(*)::INTEGER AS total_waiters,
  COUNT(*) FILTER (WHERE is_active)::INTEGER AS active_waiters,
  COALESCE(SUM(outstanding_balance_etb), 0.00)::NUMERIC(12, 2) AS total_outstanding_etb,
  COALESCE(SUM(bakery_outstanding_etb), 0.00)::NUMERIC(12, 2) AS total_bakery_outstanding_etb,
  COALESCE(SUM(drinks_outstanding_etb), 0.00)::NUMERIC(12, 2) AS total_drinks_outstanding_etb
FROM public.waiter_account_balances;

-- ---------------------------------------------------------------------------
-- 5. Least-privilege grants and cashier visibility
-- ---------------------------------------------------------------------------

REVOKE ALL ON public.waiter_ledger_entries FROM anon;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE
  ON public.waiter_ledger_entries
  FROM authenticated;
GRANT SELECT ON public.waiter_ledger_entries TO authenticated;
GRANT ALL ON public.waiter_ledger_entries TO service_role;

GRANT SELECT ON public.waiter_account_balances TO authenticated;
GRANT SELECT ON public.waiter_account_totals TO authenticated;
GRANT ALL ON public.waiter_account_balances TO service_role;
GRANT ALL ON public.waiter_account_totals TO service_role;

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
      AND entry_type = 'debit_issuance'
    )
    OR (
      (SELECT private.current_active_role()) = 'drinks_cashier'
      AND department = 'drinks'
      AND entry_type = 'debit_issuance'
    )
  );

-- ---------------------------------------------------------------------------
-- 6. Documentation comments
-- ---------------------------------------------------------------------------

COMMENT ON COLUMN public.waiter_ledger_entries.source_type IS
  'Generated source category: fulfillment_issue, settlement, reversal, or adjustment.';

COMMENT ON COLUMN public.waiter_ledger_entries.source_reference IS
  'Generated reference to the source issue, order, related entry, or ledger row.';

COMMENT ON VIEW public.waiter_account_totals IS
  'Derived aggregate of all waiter account balances in ETB.';

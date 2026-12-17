-- Migration 0006: Immutable Waiter Financial Ledger (ETB) and System Audit Logs

CREATE TABLE public.waiter_ledger_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  waiter_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  entry_type TEXT NOT NULL CHECK (
    entry_type IN (
      'debit_issuance',
      'credit_settlement',
      'adjustment_debit',
      'adjustment_credit',
      'reversal'
    )
  ),
  direction TEXT NOT NULL CHECK (direction IN ('debit', 'credit')),
  amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
  currency TEXT NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB'),
  department TEXT CHECK (department IN ('bakery', 'drinks')),
  order_id UUID REFERENCES public.orders(id) ON DELETE RESTRICT,
  fulfillment_id UUID REFERENCES public.order_fulfillments(id) ON DELETE RESTRICT,
  related_entry_id UUID REFERENCES public.waiter_ledger_entries(id) ON DELETE RESTRICT,
  reference_note TEXT,
  recorded_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_ledger_type_direction CHECK (
    (entry_type IN ('debit_issuance', 'adjustment_debit') AND direction = 'debit')
    OR (entry_type IN ('credit_settlement', 'adjustment_credit') AND direction = 'credit')
    OR (entry_type = 'reversal' AND related_entry_id IS NOT NULL)
  ),
  CONSTRAINT chk_ledger_issuance_links CHECK (
    entry_type <> 'debit_issuance'
    OR (order_id IS NOT NULL AND fulfillment_id IS NOT NULL AND department IS NOT NULL)
  )
);

CREATE INDEX idx_waiter_ledger_waiter_created
  ON public.waiter_ledger_entries (waiter_id, created_at DESC);

CREATE INDEX idx_waiter_ledger_order_id
  ON public.waiter_ledger_entries (order_id)
  WHERE order_id IS NOT NULL;

CREATE INDEX idx_waiter_ledger_fulfillment_id
  ON public.waiter_ledger_entries (fulfillment_id)
  WHERE fulfillment_id IS NOT NULL;

CREATE INDEX idx_waiter_ledger_recorded_by
  ON public.waiter_ledger_entries (recorded_by);

CREATE TRIGGER trg_waiter_ledger_immutable
  BEFORE UPDATE OR DELETE ON public.waiter_ledger_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

-- Derived waiter balance view in ETB (inherits caller RLS via security_invoker).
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
  MAX(e.created_at) AS last_entry_at
FROM public.users u
LEFT JOIN public.waiter_ledger_entries e
  ON e.waiter_id = u.id
WHERE u.role = 'waiter'
GROUP BY u.id, u.full_name, u.is_active;

CREATE TABLE public.audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  actor_role TEXT NOT NULL CHECK (
    actor_role IN ('admin', 'baker', 'bakery_cashier', 'drinks_cashier', 'waiter')
  ),
  action TEXT NOT NULL CHECK (char_length(btrim(action)) > 0),
  entity_type TEXT NOT NULL CHECK (char_length(btrim(entity_type)) > 0),
  entity_id UUID NOT NULL,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_logs_entity_created
  ON public.audit_logs (entity_type, entity_id, created_at DESC);

CREATE INDEX idx_audit_logs_actor_created
  ON public.audit_logs (actor_id, created_at DESC);

CREATE INDEX idx_audit_logs_action_created
  ON public.audit_logs (action, created_at DESC);

CREATE TRIGGER trg_audit_logs_immutable
  BEFORE UPDATE OR DELETE ON public.audit_logs
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_row_mutation();

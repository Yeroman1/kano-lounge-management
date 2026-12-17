-- Migration 0001: Extensions, Private Schema, and Shared Trigger Functions
-- Reversible note: DROP FUNCTION / DROP SCHEMA private CASCADE if rolling back empty DB.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;

-- Automatically updates updated_at timestamp on row modification.
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- Enforces append-only immutability on financial, stock, and audit ledger tables.
CREATE OR REPLACE FUNCTION public.prevent_row_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'Table %.% is append-only; % operations are prohibited.',
    TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_OP;
END;
$$;

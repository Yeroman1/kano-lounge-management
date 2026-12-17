-- Migration 0002: Users, Roles, and Active Role Lookup Helper

CREATE TABLE public.users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  full_name TEXT NOT NULL CHECK (char_length(btrim(full_name)) > 0),
  email TEXT NOT NULL UNIQUE CHECK (char_length(btrim(email)) > 0),
  phone TEXT,
  role TEXT NOT NULL CHECK (
    role IN ('admin', 'baker', 'bakery_cashier', 'drinks_cashier', 'waiter')
  ),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_users_role_active
  ON public.users (role, is_active);

CREATE TRIGGER trg_users_updated_at
  BEFORE UPDATE ON public.users
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Returns the active operational role for the authenticated Supabase user, or NULL if inactive/unauthenticated.
CREATE OR REPLACE FUNCTION private.current_active_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT u.role
  FROM public.users u
  WHERE u.id = (SELECT auth.uid())
    AND u.is_active = true;
$$;

GRANT USAGE ON SCHEMA private TO authenticated, service_role;
REVOKE ALL ON FUNCTION private.current_active_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.current_active_role() TO authenticated, service_role;

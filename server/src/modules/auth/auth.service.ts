import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';

export type UserRole =
  | 'admin'
  | 'baker'
  | 'bakery_cashier'
  | 'drinks_cashier'
  | 'waiter';

export const USER_ROLES: readonly UserRole[] = [
  'admin',
  'baker',
  'bakery_cashier',
  'drinks_cashier',
  'waiter',
] as const;

export interface EmployeeProfile {
  id: string;
  fullName: string;
  email: string;
  phone: string | null;
  role: UserRole;
  isActive: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface AuthContext {
  userId: string;
  email: string;
  role: UserRole;
  profile: EmployeeProfile;
}

export interface VerifiedAuthUser {
  id: string;
  email: string | null;
}

export interface AuthDependencies {
  verifyAccessToken(token: string): Promise<VerifiedAuthUser>;
  loadProfile(userId: string): Promise<EmployeeProfile | null>;
}

interface UserRow {
  id: string;
  full_name: string;
  email: string;
  phone: string | null;
  role: UserRole;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

/** Columns required to build an EmployeeProfile from public.users. */
export const USER_COLUMNS =
  'id, full_name, email, phone, role, is_active, created_at, updated_at';

export function isUserRole(value: unknown): value is UserRole {
  return typeof value === 'string' && (USER_ROLES as readonly string[]).includes(value);
}

export function mapUserRow(row: UserRow): EmployeeProfile {
  if (!isUserRole(row.role)) {
    throw new AppError(
      500,
      'INVALID_STORED_ROLE',
      'Stored employee role is not recognized.',
    );
  }

  return {
    id: row.id,
    fullName: row.full_name,
    email: row.email,
    phone: row.phone,
    role: row.role,
    isActive: row.is_active,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

/** Verifies a Supabase access token through the trusted Auth server. */
export async function verifyAccessToken(token: string): Promise<VerifiedAuthUser> {
  const client = getSupabaseAdminClient();

  const { data, error } = await client.auth.getUser(token);

  if (error || !data.user) {
    throw new AppError(401, 'INVALID_TOKEN', 'Invalid or expired access token.');
  }

  return { id: data.user.id, email: data.user.email ?? null };
}

/** Loads the employee profile and operational role for an authenticated user. */
export async function loadProfile(userId: string): Promise<EmployeeProfile | null> {
  const client = getSupabaseAdminClient();

  const { data, error } = await client
    .from('users')
    .select(USER_COLUMNS)
    .eq('id', userId)
    .maybeSingle();

  if (error) {
    throw new AppError(
      500,
      'PROFILE_LOOKUP_FAILED',
      'Unable to load the employee profile.',
    );
  }

  return data ? mapUserRow(data as UserRow) : null;
}

export const defaultAuthDependencies: AuthDependencies = {
  verifyAccessToken,
  loadProfile,
};

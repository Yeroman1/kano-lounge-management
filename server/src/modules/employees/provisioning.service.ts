import crypto from 'node:crypto';
import { z } from 'zod';
import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import {
  EmployeeProfile,
  USER_COLUMNS,
  mapUserRow,
} from '../auth/auth.service';

type AdminClient = ReturnType<typeof getSupabaseAdminClient>;
type AuthUser = Awaited<
  ReturnType<AdminClient['auth']['admin']['listUsers']>
>['data']['users'][number];

/**
 * Validates administrator-supplied provisioning input. This is used by the
 * server-side CLI only; it is never reachable through the HTTP API.
 */
export const provisionEmployeeSchema = z
  .object({
    fullName: z.string().trim().min(1).max(120),
    email: z
      .string()
      .trim()
      .email()
      .max(254)
      .transform((value) => value.toLowerCase()),
    phone: z.string().trim().min(3).max(30).nullable().optional(),
    role: z.enum([
      'admin',
      'baker',
      'bakery_cashier',
      'drinks_cashier',
      'waiter',
    ]),
    password: z.string().min(8).max(72).optional(),
  })
  .strict();

export type ProvisionEmployeeInput = z.infer<typeof provisionEmployeeSchema>;

export interface ProvisionedEmployee {
  userId: string;
  fullName: string;
  email: string;
  phone: string | null;
  role: ProvisionEmployeeInput['role'];
  password: string;
  created: boolean;
  profile: EmployeeProfile;
}

export interface DemoAccountDefinition {
  email: string;
  fullName: string;
  role: ProvisionEmployeeInput['role'];
}

/**
 * Exactly seven development-only demo accounts. No business records are
 * created for them; only the Auth login and matching employee profile.
 */
export const DEMO_ACCOUNTS: readonly DemoAccountDefinition[] = [
  {
    email: 'admin@kano.demo',
    fullName: 'Demo Administrator',
    role: 'admin',
  },
  {
    email: 'baker@kano.demo',
    fullName: 'Demo Baker',
    role: 'baker',
  },
  {
    email: 'bakery.cashier@kano.demo',
    fullName: 'Demo Bakery Cashier',
    role: 'bakery_cashier',
  },
  {
    email: 'drinks.cashier@kano.demo',
    fullName: 'Demo Drinks Cashier',
    role: 'drinks_cashier',
  },
  {
    email: 'waiter1@kano.demo',
    fullName: 'Demo Waiter One',
    role: 'waiter',
  },
  {
    email: 'waiter2@kano.demo',
    fullName: 'Demo Waiter Two',
    role: 'waiter',
  },
  {
    email: 'waiter3@kano.demo',
    fullName: 'Demo Waiter Three',
    role: 'waiter',
  },
] as const;

/** Generates a unique temporary password. Never logged or committed. */
export function generateTemporaryPassword(): string {
  return crypto.randomBytes(24).toString('base64url');
}

async function findAuthUserByEmail(
  client: AdminClient,
  email: string,
): Promise<AuthUser | null> {
  const perPage = 1000;

  for (let page = 1; ; page += 1) {
    const { data, error } = await client.auth.admin.listUsers({
      page,
      perPage,
    });

    if (error) {
      throw new AppError(
        500,
        'AUTH_USER_LOOKUP_FAILED',
        'Unable to look up existing Supabase Auth logins.',
      );
    }

    const match = data.users.find(
      (user) => user.email?.toLowerCase() === email,
    );
    if (match) {
      return match;
    }

    if (data.users.length < perPage) {
      return null;
    }
  }
}

async function assertEmailOwnership(
  client: AdminClient,
  email: string,
  userId: string,
): Promise<void> {
  const { data, error } = await client
    .from('users')
    .select('id')
    .eq('email', email)
    .maybeSingle();

  if (error) {
    throw new AppError(
      500,
      'EMPLOYEE_LOOKUP_FAILED',
      'Unable to validate the employee email.',
    );
  }

  if (data && data.id !== userId) {
    throw new AppError(
      409,
      'EMAIL_ALREADY_EXISTS',
      `The email ${email} is already linked to a different employee profile.`,
    );
  }
}

/**
 * Creates (or refreshes) a Supabase Auth login and its matching public.users
 * profile. Idempotent: re-running updates the password and profile in place.
 *
 * This runs only in trusted server-side tooling using the service-role key.
 */
export async function provisionEmployee(
  input: ProvisionEmployeeInput,
): Promise<ProvisionedEmployee> {
  const parsed = provisionEmployeeSchema.parse(input);
  const client = getSupabaseAdminClient();
  const email = parsed.email;
  const password = parsed.password ?? generateTemporaryPassword();

  const existingAuthUser = await findAuthUserByEmail(client, email);
  let userId: string;
  let created: boolean;

  if (existingAuthUser) {
    const { data, error } = await client.auth.admin.updateUserById(
      existingAuthUser.id,
      {
        password,
        email_confirm: true,
        ban_duration: 'none',
        user_metadata: { full_name: parsed.fullName },
      },
    );

    if (error || !data.user) {
      throw new AppError(
        500,
        'AUTH_USER_UPDATE_FAILED',
        `Unable to refresh the Supabase Auth login for ${email}.`,
      );
    }

    userId = data.user.id;
    created = false;
  } else {
    const { data, error } = await client.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: parsed.fullName },
    });

    if (error || !data.user) {
      throw new AppError(
        400,
        'AUTH_USER_CREATE_FAILED',
        `Unable to create the Supabase Auth login for ${email}: ${error?.message ?? 'unknown error'}`,
      );
    }

    userId = data.user.id;
    created = true;
  }

  await assertEmailOwnership(client, email, userId);

  const { data: profileRow, error: profileError } = await client
    .from('users')
    .upsert(
      {
        id: userId,
        full_name: parsed.fullName,
        email,
        phone: parsed.phone ?? null,
        role: parsed.role,
        is_active: true,
      },
      { onConflict: 'id' },
    )
    .select(USER_COLUMNS)
    .single();

  if (profileError || !profileRow) {
    throw new AppError(
      500,
      'EMPLOYEE_PROFILE_UPSERT_FAILED',
      `Unable to upsert the employee profile for ${email}.`,
    );
  }

  const profile = mapUserRow(profileRow as Parameters<typeof mapUserRow>[0]);

  return {
    userId,
    fullName: profile.fullName,
    email: profile.email,
    phone: profile.phone,
    role: profile.role,
    password,
    created,
    profile,
  };
}

/** Provisions the seven development-only demo accounts. */
export async function provisionDemoAccounts(): Promise<ProvisionedEmployee[]> {
  const results: ProvisionedEmployee[] = [];

  for (const account of DEMO_ACCOUNTS) {
    results.push(
      await provisionEmployee({
        fullName: account.fullName,
        email: account.email,
        role: account.role,
      }),
    );
  }

  return results;
}

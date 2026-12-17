import fs from 'node:fs';
import path from 'node:path';

import { createClient, type SupabaseClientOptions } from '@supabase/supabase-js';
import ws from 'ws';
import { env } from '../src/config/env';

type RealtimeTransport = NonNullable<
  SupabaseClientOptions<'public'>['realtime']
>['transport'];

interface DemoCredential {
  email: string;
  fullName: string;
  role: 'admin' | 'baker' | 'bakery_cashier' | 'drinks_cashier' | 'waiter';
  userId: string;
  password: string;
  created: boolean;
}

interface CredentialsFile {
  warning: string;
  generatedAt: string;
  accounts: DemoCredential[];
}

interface MeResponse {
  user: {
    id: string;
    fullName: string;
    email: string;
    role: string;
  };
}

const CREDENTIALS_PATH = path.resolve(
  __dirname,
  '..',
  '.demo-accounts.local.json',
);
const API_BASE_URL =
  process.env.API_BASE_URL ?? 'http://localhost:4000/api/v1';

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) {
    throw new Error(message);
  }
}

async function assertApiReachable(): Promise<void> {
  try {
    const response = await fetch(`${API_BASE_URL}/health`);
    assert(response.ok, `Health check returned HTTP ${response.status}.`);
  } catch {
    throw new Error(
      `The API is not reachable at ${API_BASE_URL}. Start it with "cd server; npm run dev" and retry.`,
    );
  }
}

async function main(): Promise<void> {
  const supabaseUrl = env.SUPABASE_URL;
  const anonKey = env.SUPABASE_ANON_KEY;
  assert(supabaseUrl, 'SUPABASE_URL is not configured in server/.env.');
  assert(anonKey, 'SUPABASE_ANON_KEY is not configured in server/.env.');
  assert(
    fs.existsSync(CREDENTIALS_PATH),
    `Missing ${CREDENTIALS_PATH}. Run "npm run demo:provision" first.`,
  );

  const credentials = JSON.parse(
    fs.readFileSync(CREDENTIALS_PATH, 'utf8'),
  ) as CredentialsFile;
  assert(
    credentials.accounts.length === 7,
    `Expected 7 demo accounts, found ${credentials.accounts.length}.`,
  );

  await assertApiReachable();

  const client = createClient(supabaseUrl, anonKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
    realtime: {
      transport: ws as unknown as RealtimeTransport,
    },
  });

  const summary: Array<Record<string, string>> = [];

  for (const account of credentials.accounts) {
    const { data, error } = await client.auth.signInWithPassword({
      email: account.email,
      password: account.password,
    });

    assert(
      !error && data.session,
      `Login failed for ${account.email}: ${error?.message ?? 'no session'}.`,
    );

    const token = data.session.access_token;

    const meResponse = await fetch(`${API_BASE_URL}/me`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert(
      meResponse.status === 200,
      `${account.email}: GET /me returned HTTP ${meResponse.status}.`,
    );
    const me = (await meResponse.json()) as MeResponse;
    assert(
      me.user.id === account.userId,
      `${account.email}: /me id mismatch (${me.user.id} !== ${account.userId}).`,
    );
    assert(
      me.user.role === account.role,
      `${account.email}: expected role ${account.role}, got ${me.user.role}.`,
    );

    const employeesResponse = await fetch(`${API_BASE_URL}/employees`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const employeeAccess =
      account.role === 'admin'
        ? employeesResponse.status === 200
          ? 'allowed'
          : `unexpected ${employeesResponse.status}`
        : employeesResponse.status === 403
          ? 'denied'
          : `unexpected ${employeesResponse.status}`;
    assert(
      employeeAccess === 'allowed' || employeeAccess === 'denied',
      `${account.email}: employee route check failed (${employeeAccess}).`,
    );

    let rlsCheck = 'n/a';
    if (account.role === 'waiter') {
      const restHeaders = {
        apikey: anonKey,
        Authorization: `Bearer ${token}`,
      };

      const ownRowsResponse = await fetch(
        `${supabaseUrl}/rest/v1/users?select=id,email,role`,
        { headers: restHeaders },
      );
      assert(
        ownRowsResponse.status === 200,
        `${account.email}: RLS users read returned HTTP ${ownRowsResponse.status}.`,
      );
      const ownRows = (await ownRowsResponse.json()) as Array<{ id: string }>;
      assert(
        Array.isArray(ownRows) &&
          ownRows.length === 1 &&
          ownRows[0].id === account.userId,
        `${account.email}: expected exactly own profile row, got ${JSON.stringify(ownRows)}.`,
      );

      const otherWaiter = credentials.accounts.find(
        (candidate) =>
          candidate.role === 'waiter' && candidate.userId !== account.userId,
      );
      if (otherWaiter) {
        const crossResponse = await fetch(
          `${supabaseUrl}/rest/v1/waiter_ledger_entries?select=id&waiter_id=eq.${otherWaiter.userId}`,
          { headers: restHeaders },
        );
        assert(
          crossResponse.status === 200,
          `${account.email}: cross-ledger read returned HTTP ${crossResponse.status}.`,
        );
        const crossRows = (await crossResponse.json()) as unknown[];
        assert(
          Array.isArray(crossRows) && crossRows.length === 0,
          `${account.email}: could read another waiter's ledger entries.`,
        );
      }

      rlsCheck = 'own-row only';
    }

    await client.auth.signOut();

    summary.push({
      email: account.email,
      role: account.role,
      login: 'ok',
      me: 'ok',
      employees: employeeAccess,
      rls: rlsCheck,
    });
  }

  console.table(summary);
  console.log('\nAll seven demo accounts authenticated with the expected roles.');
}

main().catch((error: unknown) => {
  console.error('Demo verification failed:', error);
  process.exitCode = 1;
});

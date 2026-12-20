import assert from 'node:assert/strict';
import test from 'node:test';
import { SupabaseClient } from '@supabase/supabase-js';

import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import {
  LedgerTransactionsQuery,
  WaiterAccountListQuery,
} from '../src/modules/ledger/ledger.schemas';
import { SupabaseLedgerService } from '../src/modules/ledger/ledger.service';
import { AppError } from '../src/utils/appError';
import { makeProfile } from './support/server';

const WAITER_ID = '99999999-9999-4999-8999-999999999999';
const ADMIN_ID = '11111111-1111-4111-8111-111111111111';
const ISSUE_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const ORDER_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const NOW = '2026-12-16T10:00:00.000Z';

function actor(role: UserRole, userId = WAITER_ID): AuthContext {
  const profile = makeProfile({ id: userId, role });
  return {
    userId: profile.id,
    email: profile.email,
    role: profile.role,
    profile,
  };
}

const ACCOUNT_ROW = {
  waiter_id: WAITER_ID,
  waiter_name: 'Demo Waiter One',
  is_active: true,
  total_debits_etb: '120.00',
  total_credits_etb: '20.00',
  outstanding_balance_etb: '100.00',
  bakery_debits_etb: '70.00',
  bakery_credits_etb: '10.00',
  bakery_outstanding_etb: '60.00',
  drinks_debits_etb: '50.00',
  drinks_credits_etb: '10.00',
  drinks_outstanding_etb: '40.00',
  entry_count: '3',
  last_entry_at: NOW,
};

const TOTALS_ROW = {
  total_waiters: '3',
  active_waiters: '2',
  total_outstanding_etb: '450.00',
  total_bakery_outstanding_etb: '250.00',
  total_drinks_outstanding_etb: '200.00',
};

const TRANSACTION_ROW = {
  id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  waiter_id: WAITER_ID,
  entry_type: 'debit_issuance',
  direction: 'debit',
  amount: '35.00',
  currency: 'ETB',
  department: 'bakery',
  source_type: 'fulfillment_issue',
  source_reference: ISSUE_ID,
  order_id: ORDER_ID,
  fulfillment_id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  issue_id: ISSUE_ID,
  related_entry_id: null,
  reference_note: 'Issued bakery items for ORD-000123',
  recorded_by: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  created_at: NOW,
  order: { order_number: 'ORD-000123' },
  issue: {
    id: ISSUE_ID,
    total_amount: '35.00',
    items: [
      {
        product_name_snapshot: 'Fresh Bread',
        unit_of_measure_snapshot: 'unit',
        unit_price_snapshot: '35.00',
        quantity_issued: '1.000',
        line_total: '35.00',
      },
    ],
  },
  waiter: { full_name: 'Demo Waiter One' },
  recorded_by_user: { full_name: 'Demo Bakery Cashier' },
};

interface QueryCall {
  method: string;
  args: unknown[];
}

class QueryMock {
  readonly calls: QueryCall[] = [];

  constructor(
    readonly table: string,
    private readonly resolveQuery: (query: QueryMock) => unknown,
  ) {}

  private record(method: string, args: unknown[]): this {
    this.calls.push({ method, args });
    return this;
  }

  select(...args: unknown[]): this {
    return this.record('select', args);
  }

  eq(...args: unknown[]): this {
    return this.record('eq', args);
  }

  ilike(...args: unknown[]): this {
    return this.record('ilike', args);
  }

  gte(...args: unknown[]): this {
    return this.record('gte', args);
  }

  lte(...args: unknown[]): this {
    return this.record('lte', args);
  }

  order(...args: unknown[]): this {
    return this.record('order', args);
  }

  limit(...args: unknown[]): Promise<unknown> {
    this.record('limit', args);
    return Promise.resolve(this.resolveQuery(this));
  }

  range(...args: unknown[]): Promise<unknown> {
    this.record('range', args);
    return Promise.resolve(this.resolveQuery(this));
  }

  maybeSingle(): Promise<unknown> {
    this.record('maybeSingle', []);
    return Promise.resolve(this.resolveQuery(this));
  }

  single(): Promise<unknown> {
    this.record('single', []);
    return Promise.resolve(this.resolveQuery(this));
  }
}

function buildMock(options: {
  accountRow?: typeof ACCOUNT_ROW | null;
  accounts?: Array<typeof ACCOUNT_ROW>;
  totals?: typeof TOTALS_ROW;
  transactions?: Array<typeof TRANSACTION_ROW>;
} = {}) {
  const queries: QueryMock[] = [];
  const accounts = options.accounts ?? [ACCOUNT_ROW];
  const transactions = options.transactions ?? [TRANSACTION_ROW];

  const client = {
    from(table: string) {
      const query = new QueryMock(table, (current) => {
        if (table === 'waiter_account_balances') {
          const isSingle = current.calls.some(
            (call) => call.method === 'maybeSingle',
          );
          return isSingle
            ? {
                data:
                  options.accountRow === undefined
                    ? ACCOUNT_ROW
                    : options.accountRow,
                error: null,
              }
            : { data: accounts, error: null, count: accounts.length };
        }

        if (table === 'waiter_account_totals') {
          return {
            data: options.totals ?? TOTALS_ROW,
            error: null,
          };
        }

        if (table === 'waiter_ledger_entries') {
          return {
            data: transactions,
            error: null,
            count: transactions.length,
          };
        }

        throw new Error(`Unexpected table ${table}`);
      });

      queries.push(query);
      return query;
    },
  } as unknown as SupabaseClient;

  return { client, queries };
}

function hasEq(
  query: QueryMock,
  column: string,
  value: unknown,
): boolean {
  return query.calls.some(
    (call) =>
      call.method === 'eq' && call.args[0] === column && call.args[1] === value,
  );
}

function getLedgerQuery(queries: QueryMock[]): QueryMock {
  const query = queries.find(
    (candidate) => candidate.table === 'waiter_ledger_entries',
  );
  assert.ok(query, 'Expected a ledger transaction query.');
  return query;
}

test('waiter account detail maps balances and recent transactions', async () => {
  const { client, queries } = buildMock();
  const service = new SupabaseLedgerService(() => client);

  const result = await service.getMyAccount(actor('waiter'));

  assert.equal(result.account.waiterId, WAITER_ID);
  assert.equal(result.account.totalDebits, 120);
  assert.equal(result.account.totalCredits, 20);
  assert.equal(result.account.outstandingBalance, 100);
  assert.equal(result.account.bakeryOutstanding, 60);
  assert.equal(result.account.drinksOutstanding, 40);
  assert.equal(result.account.entryCount, 3);
  assert.equal(result.recentTransactions.length, 1);
  assert.equal(result.recentTransactions[0].orderNumber, 'ORD-000123');
  assert.equal(result.recentTransactions[0].sourceType, 'fulfillment_issue');
  assert.equal(result.recentTransactions[0].items[0].productName, 'Fresh Bread');

  const ledgerQuery = getLedgerQuery(queries);
  assert.ok(hasEq(ledgerQuery, 'waiter_id', WAITER_ID));
  assert.ok(
    ledgerQuery.calls.some(
      (call) => call.method === 'limit' && call.args[0] === 5,
    ),
  );
});

test('waiter transaction history applies department, type, and date filters', async () => {
  const { client, queries } = buildMock();
  const service = new SupabaseLedgerService(() => client);

  const query: LedgerTransactionsQuery = {
    department: 'bakery',
    entryType: 'debit_issuance',
    from: '2026-12-01T00:00:00.000Z',
    to: '2026-12-31T23:59:59.000Z',
    page: 2,
    pageSize: 5,
  };

  const result = await service.getMyTransactions(actor('waiter'), query);

  assert.equal(result.transactions.length, 1);
  assert.deepEqual(result.pagination, {
    page: 2,
    pageSize: 5,
    total: 1,
    totalPages: 1,
  });

  const ledgerQuery = getLedgerQuery(queries);
  assert.ok(hasEq(ledgerQuery, 'waiter_id', WAITER_ID));
  assert.ok(hasEq(ledgerQuery, 'department', 'bakery'));
  assert.ok(hasEq(ledgerQuery, 'entry_type', 'debit_issuance'));
  assert.ok(
    ledgerQuery.calls.some(
      (call) =>
        call.method === 'gte' &&
        call.args[0] === 'created_at' &&
        call.args[1] === query.from,
    ),
  );
  assert.ok(
    ledgerQuery.calls.some(
      (call) =>
        call.method === 'lte' &&
        call.args[0] === 'created_at' &&
        call.args[1] === query.to,
    ),
  );
  assert.ok(
    ledgerQuery.calls.some(
      (call) =>
        call.method === 'range' &&
        call.args[0] === 5 &&
        call.args[1] === 9,
    ),
  );
});

test('admin account list maps totals, search, and active filtering', async () => {
  const { client, queries } = buildMock();
  const service = new SupabaseLedgerService(() => client);

  const query: WaiterAccountListQuery = {
    search: 'Demo',
    includeInactive: false,
    page: 1,
    pageSize: 10,
  };

  const result = await service.listAccounts(actor('admin', ADMIN_ID), query);

  assert.equal(result.accounts.length, 1);
  assert.equal(result.totals.totalWaiters, 3);
  assert.equal(result.totals.activeWaiters, 2);
  assert.equal(result.totals.totalOutstanding, 450);

  const accountQuery = queries.find(
    (candidate) => candidate.table === 'waiter_account_balances',
  );
  assert.ok(accountQuery, 'Expected an account balance query.');
  assert.ok(
    accountQuery.calls.some(
      (call) =>
        call.method === 'ilike' &&
        call.args[0] === 'waiter_name' &&
        call.args[1] === '%Demo%',
    ),
  );
  assert.ok(hasEq(accountQuery, 'is_active', true));

  const totalsQuery = queries.find(
    (candidate) => candidate.table === 'waiter_account_totals',
  );
  assert.ok(totalsQuery, 'Expected a totals query.');
});

test('unknown waiter account returns 404', async () => {
  const { client } = buildMock({ accountRow: null });
  const service = new SupabaseLedgerService(() => client);

  await assert.rejects(
    () => service.getAccount(WAITER_ID, actor('admin', ADMIN_ID)),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 404 &&
      error.code === 'WAITER_ACCOUNT_NOT_FOUND',
  );
});

test('role guards reject cross-role account access', async () => {
  const { client } = buildMock();
  const service = new SupabaseLedgerService(() => client);

  await assert.rejects(
    () => service.getMyAccount(actor('admin', ADMIN_ID)),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 403 &&
      error.code === 'FORBIDDEN',
  );

  await assert.rejects(
    () =>
      service.listAccounts(actor('waiter'), {
        includeInactive: true,
        page: 1,
        pageSize: 20,
      }),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 403 &&
      error.code === 'FORBIDDEN',
  );
});

test('admin waiter history uses the selected waiter id', async () => {
  const { client, queries } = buildMock();
  const service = new SupabaseLedgerService(() => client);

  await service.listTransactionsForWaiter(
    WAITER_ID,
    actor('admin', ADMIN_ID),
    { page: 1, pageSize: 20 },
  );

  const ledgerQuery = getLedgerQuery(queries);
  assert.ok(hasEq(ledgerQuery, 'waiter_id', WAITER_ID));
});

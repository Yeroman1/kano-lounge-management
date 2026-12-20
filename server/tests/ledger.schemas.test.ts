import assert from 'node:assert/strict';
import test from 'node:test';

import {
  ledgerTransactionsQuerySchema,
  waiterAccountListQuerySchema,
  waiterAccountParamsSchema,
} from '../src/modules/ledger/ledger.schemas';

test('waiter account list query applies defaults', () => {
  const query = waiterAccountListQuerySchema.parse({});

  assert.equal(query.page, 1);
  assert.equal(query.pageSize, 20);
  assert.equal(query.includeInactive, true);
  assert.equal(query.search, undefined);
});

test('waiter account list query accepts search and inactive filtering', () => {
  const query = waiterAccountListQuerySchema.parse({
    search: '  Demo Waiter  ',
    includeInactive: 'false',
    page: '2',
    pageSize: '10',
  });

  assert.equal(query.search, 'Demo Waiter');
  assert.equal(query.includeInactive, false);
  assert.equal(query.page, 2);
  assert.equal(query.pageSize, 10);
});

test('waiter account list query rejects unknown parameters', () => {
  assert.throws(() =>
    waiterAccountListQuerySchema.parse({ waiterId: 'unexpected' }),
  );
});

test('ledger transaction query normalizes filters and dates', () => {
  const query = ledgerTransactionsQuerySchema.parse({
    department: 'bakery',
    entryType: 'debit_issuance',
    from: '2026-12-01',
    to: '2026-12-31T23:59:59.000Z',
    page: '2',
    pageSize: '5',
  });

  assert.equal(query.department, 'bakery');
  assert.equal(query.entryType, 'debit_issuance');
  assert.equal(query.from, '2026-12-01T00:00:00.000Z');
  assert.equal(query.to, '2026-12-31T23:59:59.000Z');
  assert.equal(query.page, 2);
  assert.equal(query.pageSize, 5);
});

test('ledger transaction query rejects a reversed date range', () => {
  assert.throws(() =>
    ledgerTransactionsQuerySchema.parse({
      from: '2026-12-31',
      to: '2026-12-01',
    }),
  );
});

test('ledger transaction query rejects unsupported entry types', () => {
  assert.throws(() =>
    ledgerTransactionsQuerySchema.parse({ entryType: 'payment' }),
  );
});

test('waiter account params require a UUID', () => {
  const params = waiterAccountParamsSchema.parse({
    waiterId: '99999999-9999-4999-8999-999999999999',
  });
  assert.equal(params.waiterId, '99999999-9999-4999-8999-999999999999');
  assert.throws(() => waiterAccountParamsSchema.parse({ waiterId: 'waiter-1' }));
});

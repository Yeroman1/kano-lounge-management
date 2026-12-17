import assert from 'node:assert/strict';
import test from 'node:test';
import {
  DEMO_ACCOUNTS,
  generateTemporaryPassword,
  provisionEmployeeSchema,
} from '../src/modules/employees/provisioning.service';

const EXPECTED_EMAILS = [
  'admin@kano.demo',
  'baker@kano.demo',
  'bakery.cashier@kano.demo',
  'drinks.cashier@kano.demo',
  'waiter1@kano.demo',
  'waiter2@kano.demo',
  'waiter3@kano.demo',
];

test('exactly seven demo accounts are defined', () => {
  assert.equal(DEMO_ACCOUNTS.length, 7);
});

test('demo accounts match the required role distribution', () => {
  const counts = DEMO_ACCOUNTS.reduce<Record<string, number>>(
    (acc, account) => {
      acc[account.role] = (acc[account.role] ?? 0) + 1;
      return acc;
    },
    {},
  );

  assert.equal(counts.admin, 1);
  assert.equal(counts.baker, 1);
  assert.equal(counts.bakery_cashier, 1);
  assert.equal(counts.drinks_cashier, 1);
  assert.equal(counts.waiter, 3);
});

test('demo accounts use the documented unique identifiers', () => {
  const emails = DEMO_ACCOUNTS.map((account) => account.email).sort();
  assert.deepEqual(emails, [...EXPECTED_EMAILS].sort());
  assert.equal(new Set(emails).size, emails.length);
});

test('demo accounts have unique, identifiable employee names', () => {
  const names = DEMO_ACCOUNTS.map((account) => account.fullName);
  assert.equal(new Set(names).size, names.length);
  for (const name of names) {
    assert.match(name, /^Demo /);
  }
});

test('waiter demo accounts are three distinct identities', () => {
  const waiters = DEMO_ACCOUNTS.filter((account) => account.role === 'waiter');
  assert.equal(waiters.length, 3);
  assert.equal(new Set(waiters.map((waiter) => waiter.email)).size, 3);
  assert.equal(new Set(waiters.map((waiter) => waiter.fullName)).size, 3);
});

test('generated temporary passwords are unique and strong enough', () => {
  const first = generateTemporaryPassword();
  const second = generateTemporaryPassword();
  assert.notEqual(first, second);
  assert.ok(first.length >= 8);
  assert.ok(first.length <= 72);
  assert.match(first, /^[A-Za-z0-9_-]+$/);
});

test('provisioning schema normalizes email and accepts each role', () => {
  for (const role of [
    'admin',
    'baker',
    'bakery_cashier',
    'drinks_cashier',
    'waiter',
  ]) {
    const result = provisionEmployeeSchema.safeParse({
      fullName: 'New Employee',
      email: 'New.Employee@Kano.Demo',
      role,
    });
    assert.equal(result.success, true, `role ${role} should be accepted`);
    if (result.success) {
      assert.equal(result.data.email, 'new.employee@kano.demo');
    }
  }
});

test('provisioning schema rejects unknown roles, short passwords, and extra fields', () => {
  assert.equal(
    provisionEmployeeSchema.safeParse({
      fullName: 'New Employee',
      email: 'new@kano.demo',
      role: 'manager',
    }).success,
    false,
  );

  assert.equal(
    provisionEmployeeSchema.safeParse({
      fullName: 'New Employee',
      email: 'new@kano.demo',
      role: 'waiter',
      password: 'short',
    }).success,
    false,
  );

  assert.equal(
    provisionEmployeeSchema.safeParse({
      fullName: 'New Employee',
      email: 'new@kano.demo',
      role: 'waiter',
      isActive: false,
    }).success,
    false,
  );
});

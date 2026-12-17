import assert from 'node:assert/strict';
import test from 'node:test';
import {
  updateEmployeeSchema,
  updateRoleSchema,
  updateStatusSchema,
} from '../src/modules/employees/employees.schemas';

test('update employee schema requires at least one field', () => {
  const result = updateEmployeeSchema.safeParse({});
  assert.equal(result.success, false);
});

test('update employee schema accepts a phone-only update', () => {
  const result = updateEmployeeSchema.safeParse({ phone: '+251922000000' });
  assert.equal(result.success, true);
});

test('update role schema only accepts the five authorized roles', () => {
  for (const role of [
    'admin',
    'baker',
    'bakery_cashier',
    'drinks_cashier',
    'waiter',
  ]) {
    assert.equal(updateRoleSchema.safeParse({ role }).success, true);
  }
  assert.equal(updateRoleSchema.safeParse({ role: 'super_admin' }).success, false);
});

test('update status schema requires a boolean', () => {
  assert.equal(updateStatusSchema.safeParse({ isActive: false }).success, true);
  assert.equal(updateStatusSchema.safeParse({ isActive: 'false' }).success, false);
});

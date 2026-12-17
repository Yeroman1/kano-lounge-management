import assert from 'node:assert/strict';
import test from 'node:test';
import {
  categoryVisibilityForRole,
  escapeLikePattern,
  productVisibilityForRole,
} from '../src/modules/menu/menu.visibility';

test('admin product visibility is unrestricted', () => {
  assert.deepEqual(productVisibilityForRole('admin'), {
    requireActive: false,
    requireAvailable: false,
    departments: null,
  });
});

test('waiter product visibility requires active and available products', () => {
  assert.deepEqual(productVisibilityForRole('waiter'), {
    requireActive: true,
    requireAvailable: true,
    departments: null,
  });
});

test('bakery roles only see active bakery products', () => {
  for (const role of ['baker', 'bakery_cashier'] as const) {
    assert.deepEqual(productVisibilityForRole(role), {
      requireActive: true,
      requireAvailable: false,
      departments: ['bakery'],
    });
  }
});

test('drinks cashier only sees active drinks products', () => {
  assert.deepEqual(productVisibilityForRole('drinks_cashier'), {
    requireActive: true,
    requireAvailable: false,
    departments: ['drinks'],
  });
});

test('deactivated or unavailable products are not orderable by waiters', () => {
  const visibility = productVisibilityForRole('waiter');
  const isOrderable = (product: {
    isActive: boolean;
    isAvailable: boolean;
  }): boolean =>
    (!visibility.requireActive || product.isActive) &&
    (!visibility.requireAvailable || product.isAvailable);

  assert.equal(isOrderable({ isActive: true, isAvailable: true }), true);
  assert.equal(isOrderable({ isActive: false, isAvailable: true }), false);
  assert.equal(isOrderable({ isActive: true, isAvailable: false }), false);
  assert.equal(isOrderable({ isActive: false, isAvailable: false }), false);
});

test('category visibility follows the same role departments', () => {
  assert.deepEqual(categoryVisibilityForRole('admin'), {
    requireActive: false,
    departments: null,
  });
  assert.deepEqual(categoryVisibilityForRole('waiter'), {
    requireActive: true,
    departments: null,
  });
  assert.deepEqual(categoryVisibilityForRole('baker'), {
    requireActive: true,
    departments: ['bakery'],
  });
  assert.deepEqual(categoryVisibilityForRole('drinks_cashier'), {
    requireActive: true,
    departments: ['drinks'],
  });
});

test('search patterns escape LIKE wildcard characters', () => {
  assert.equal(escapeLikePattern('100% bread'), '100\\% bread');
  assert.equal(escapeLikePattern('a_b'), 'a\\_b');
  assert.equal(escapeLikePattern('back\\slash'), 'back\\\\slash');
});

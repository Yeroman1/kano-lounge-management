import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import test from 'node:test';

import {
  cancelOrderSchema,
  createOrderSchema,
  departmentQueueQuerySchema,
  departmentStockQuerySchema,
  departmentTransactionsQuerySchema,
  listOrdersQuerySchema,
  orderFulfillmentItemParamsSchema,
  orderFulfillmentParamsSchema,
  updateFulfillmentSchema,
  updateItemStatusSchema,
} from '../src/modules/orders/orders.schemas';

const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';
const OTHER_PRODUCT_ID = '77777777-7777-4777-8777-777777777777';

test('create order schema accepts a valid mixed-department payload', () => {
  const result = createOrderSchema.safeParse({
    idempotencyKey: crypto.randomUUID(),
    tableReference: '  Table 4  ',
    notes: '  No cutlery  ',
    items: [
      {
        productId: PRODUCT_ID,
        quantity: 2,
        itemNote: '  Warm it up  ',
      },
      {
        productId: OTHER_PRODUCT_ID,
        quantity: 1.5,
      },
    ],
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.tableReference, 'Table 4');
    assert.equal(result.data.notes, 'No cutlery');
    assert.equal(result.data.items[0].itemNote, 'Warm it up');
  }
});

test('create order schema rejects empty, duplicate, and invalid items', () => {
  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      items: [],
    }).success,
    false,
  );

  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      items: [
        { productId: PRODUCT_ID, quantity: 1 },
        { productId: PRODUCT_ID, quantity: 2 },
      ],
    }).success,
    false,
  );

  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      items: [{ productId: PRODUCT_ID, quantity: 0 }],
    }).success,
    false,
  );

  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      items: [{ productId: PRODUCT_ID, quantity: 1.2345 }],
    }).success,
    false,
  );
});

test('create order schema enforces idempotency and note lengths', () => {
  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: 'short',
      items: [{ productId: PRODUCT_ID, quantity: 1 }],
    }).success,
    false,
  );

  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      notes: 'x'.repeat(1001),
      items: [{ productId: PRODUCT_ID, quantity: 1 }],
    }).success,
    false,
  );

  assert.equal(
    createOrderSchema.safeParse({
      idempotencyKey: crypto.randomUUID(),
      items: [{ productId: PRODUCT_ID, quantity: 1, itemNote: 'x'.repeat(501) }],
    }).success,
    false,
  );
});

test('department queue and fulfillment schemas validate statuses', () => {
  const queue = departmentQueueQuerySchema.safeParse({ status: 'preparing' });
  assert.equal(queue.success, true);

  assert.equal(
    departmentQueueQuerySchema.safeParse({ status: 'issued' }).success,
    true,
  );
  assert.equal(
    departmentQueueQuerySchema.safeParse({ pageSize: 51 }).success,
    false,
  );

  assert.equal(
    orderFulfillmentParamsSchema.safeParse({
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      department: 'drinks',
    }).success,
    true,
  );
  assert.equal(
    orderFulfillmentParamsSchema.safeParse({
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      department: 'front-desk',
    }).success,
    false,
  );

  assert.equal(
    updateFulfillmentSchema.safeParse({ status: 'ready' }).success,
    true,
  );
  assert.equal(
    updateFulfillmentSchema.safeParse({ status: 'issued' }).success,
    false,
  );
  assert.equal(
    updateFulfillmentSchema.safeParse({ status: 'ready', extra: true }).success,
    false,
  );

  assert.equal(
    updateItemStatusSchema.safeParse({ status: 'preparing' }).success,
    true,
  );
  assert.equal(
    updateItemStatusSchema.safeParse({ status: 'issued' }).success,
    false,
  );
  assert.equal(
    updateItemStatusSchema.safeParse({ status: 'ready', extra: true }).success,
    false,
  );

  assert.equal(
    orderFulfillmentItemParamsSchema.safeParse({
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      department: 'drinks',
      itemId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    }).success,
    true,
  );
  assert.equal(
    orderFulfillmentItemParamsSchema.safeParse({
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      department: 'drinks',
      itemId: 'not-a-uuid',
    }).success,
    false,
  );

  assert.equal(
    departmentQueueQuerySchema.safeParse({ department: 'bakery' }).success,
    true,
  );
  assert.equal(
    departmentQueueQuerySchema.safeParse({ department: 'front-desk' }).success,
    false,
  );
  assert.equal(
    departmentStockQuerySchema.safeParse({ department: 'drinks' }).success,
    true,
  );
  assert.equal(
    departmentTransactionsQuerySchema.safeParse({
      department: 'drinks',
      pageSize: 10,
    }).success,
    true,
  );
});

test('cancellation schema accepts optional bounded reasons', () => {
  assert.equal(cancelOrderSchema.safeParse({}).success, true);
  assert.equal(
    cancelOrderSchema.safeParse({ reason: 'Customer left' }).success,
    true,
  );
  assert.equal(
    cancelOrderSchema.safeParse({ reason: 'x'.repeat(501) }).success,
    false,
  );
});

test('list orders query accepts an optional exact status', () => {
  const parsed = listOrdersQuerySchema.safeParse({
    view: 'history',
    status: 'served',
  });
  assert.equal(parsed.success, true);
  if (parsed.success) {
    assert.equal(parsed.data.status, 'served');
  }

  assert.equal(
    listOrdersQuerySchema.safeParse({ status: 'unknown' }).success,
    false,
  );
});

test('list orders query provides safe defaults and rejects oversized pages', () => {
  const defaults = listOrdersQuerySchema.safeParse({});
  assert.equal(defaults.success, true);
  if (defaults.success) {
    assert.equal(defaults.data.view, 'active');
    assert.equal(defaults.data.page, 1);
    assert.equal(defaults.data.pageSize, 20);
  }

  assert.equal(
    listOrdersQuerySchema.safeParse({ pageSize: 51 }).success,
    false,
  );
  assert.equal(
    listOrdersQuerySchema.safeParse({ view: 'everything' }).success,
    false,
  );
});

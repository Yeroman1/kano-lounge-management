import assert from 'node:assert/strict';
import test from 'node:test';
import { SupabaseClient } from '@supabase/supabase-js';

import { AuditEntry } from '../src/modules/audit/audit.service';
import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import {
  assertDepartmentActor,
  assertOrderReadable,
  departmentForRole,
  resolveDepartmentRead,
  SupabaseOrderService,
} from '../src/modules/orders/orders.service';
import { AppError } from '../src/utils/appError';
import { makeProfile } from './support/server';

const WAITER_ID = '99999999-9999-4999-8999-999999999999';
const OTHER_WAITER_ID = '88888888-8888-4888-8888-888888888888';
const BAKERY_PRODUCT_ID = '66666666-6666-4666-8666-666666666666';
const DRINKS_PRODUCT_ID = '77777777-7777-4777-8777-777777777777';
const ORDER_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ORDER_ITEM_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

function actor(role: UserRole, userId = OTHER_WAITER_ID): AuthContext {
  const profile = makeProfile({ id: userId, role });
  return {
    userId: profile.id,
    email: profile.email,
    role: profile.role,
    profile,
  };
}

interface MockProductRow {
  id: string;
  name: string;
  unit_price: string;
  unit_of_measure: string;
  is_active: boolean;
  is_available: boolean;
  category: {
    name: string;
    department: 'bakery' | 'drinks';
    is_active: boolean;
  };
}

function buildOrderServiceMock(options: {
  products: MockProductRow[];
  wasCreated?: boolean;
}) {
  const rpcCalls: Array<{ fn: string; params: Record<string, unknown> }> = [];
  const auditLogs: AuditEntry[] = [];
  const now = '2026-12-14T10:00:00.000Z';

  const mockClient = {
    from(table: string) {
      if (table === 'products') {
        return {
          select() {
            return {
              async in(_col: string, ids: string[]) {
                return {
                  data: options.products.filter((p) => ids.includes(p.id)),
                  error: null,
                };
              },
            };
          },
        };
      }
      if (table === 'orders') {
        return {
          select() {
            return {
              eq() {
                return {
                  async maybeSingle() {
                    return {
                      data: {
                        id: ORDER_ID,
                        order_number: 'ORD-000001',
                        waiter_id: WAITER_ID,
                        table_reference: 'Table 3',
                        notes: null,
                        status: 'open',
                        total_amount: '150.00',
                        currency: 'ETB',
                        created_at: now,
                        updated_at: now,
                        collected_at: null,
                        served_at: null,
                        cancelled_at: null,
                        waiter: { full_name: 'Waiter One' },
                      },
                      error: null,
                    };
                  },
                };
              },
            };
          },
        };
      }
      if (table === 'order_fulfillments') {
        return {
          select() {
            return {
              async in() {
                return {
                  data: [
                    {
                      id: 'fulfillment-bakery',
                      order_id: ORDER_ID,
                      department: 'bakery',
                      status: 'pending',
                      handled_by: null,
                      issued_at: null,
                      created_at: now,
                      updated_at: now,
                      handled_by_user: null,
                    },
                    {
                      id: 'fulfillment-drinks',
                      order_id: ORDER_ID,
                      department: 'drinks',
                      status: 'pending',
                      handled_by: null,
                      issued_at: null,
                      created_at: now,
                      updated_at: now,
                      handled_by_user: null,
                    },
                  ],
                  error: null,
                };
              },
            };
          },
        };
      }
      if (table === 'order_items') {
        return {
          select() {
            return {
              async in() {
                return { data: [], error: null };
              },
            };
          },
        };
      }
      throw new Error(`Unexpected table ${table}`);
    },
    async rpc(fn: string, params: Record<string, unknown>) {
      rpcCalls.push({ fn, params });
      return {
        data: [
          {
            created_order_id: ORDER_ID,
            was_created: options.wasCreated ?? true,
          },
        ],
        error: null,
      };
    },
  } as unknown as SupabaseClient;

  const service = new SupabaseOrderService(
    () => mockClient,
    async (entry) => {
      auditLogs.push(entry);
    },
  );

  return { service, rpcCalls, auditLogs };
}

test('departmentForRole maps only cashier roles to departments', () => {
  assert.equal(departmentForRole('bakery_cashier'), 'bakery');
  assert.equal(departmentForRole('drinks_cashier'), 'drinks');
  assert.equal(departmentForRole('waiter'), null);
  assert.equal(departmentForRole('baker'), null);
  assert.equal(departmentForRole('admin'), null);
});

test('assertDepartmentActor rejects a mismatched department', () => {
  assert.doesNotThrow(() =>
    assertDepartmentActor(actor('bakery_cashier'), 'bakery'),
  );
  assert.doesNotThrow(() =>
    assertDepartmentActor(actor('drinks_cashier'), 'drinks'),
  );

  assert.throws(
    () => assertDepartmentActor(actor('bakery_cashier'), 'drinks'),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 403 &&
      error.code === 'FORBIDDEN',
  );
  assert.throws(
    () => assertDepartmentActor(actor('waiter'), 'bakery'),
    (error: unknown) =>
      error instanceof AppError && error.statusCode === 403,
  );
});

test('assertOrderReadable scopes waiters to their own orders', () => {
  assert.doesNotThrow(() =>
    assertOrderReadable({ waiter_id: WAITER_ID }, actor('waiter', WAITER_ID)),
  );
  assert.doesNotThrow(() =>
    assertOrderReadable({ waiter_id: WAITER_ID }, actor('admin')),
  );

  assert.throws(
    () => assertOrderReadable({ waiter_id: WAITER_ID }, actor('waiter')),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 404 &&
      error.code === 'ORDER_NOT_FOUND',
  );

  assert.throws(
    () =>
      assertOrderReadable(
        { waiter_id: WAITER_ID },
        actor('bakery_cashier'),
      ),
    (error: unknown) =>
      error instanceof AppError && error.statusCode === 404,
  );
});

test('resolveDepartmentRead pins cashiers and requires an admin selection', () => {
  assert.equal(resolveDepartmentRead(actor('drinks_cashier'), undefined), 'drinks');
  assert.equal(
    resolveDepartmentRead(actor('drinks_cashier'), 'drinks'),
    'drinks',
  );
  assert.equal(resolveDepartmentRead(actor('admin'), 'bakery'), 'bakery');

  assert.throws(
    () => resolveDepartmentRead(actor('drinks_cashier'), 'bakery'),
    (error: unknown) =>
      error instanceof AppError && error.statusCode === 403,
  );
  assert.throws(
    () => resolveDepartmentRead(actor('admin'), undefined),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 400 &&
      error.code === 'DEPARTMENT_REQUIRED',
  );
  assert.throws(
    () => resolveDepartmentRead(actor('waiter', WAITER_ID), 'bakery'),
    (error: unknown) =>
      error instanceof AppError && error.statusCode === 403,
  );
});

test('SupabaseOrderService sends drinks item status changes through the RPC', async () => {
  const rpcCalls: Array<{ fn: string; params: Record<string, unknown> }> = [];
  const mockClient = {
    async rpc(fn: string, params: Record<string, unknown>) {
      rpcCalls.push({ fn, params });
      return {
        data: null,
        error: {
          code: 'P0001',
          message: 'Invalid item status transition.',
          details: '',
          hint: '',
        },
      };
    },
  } as unknown as SupabaseClient;

  const service = new SupabaseOrderService(
    () => mockClient,
    async () => undefined,
  );

  await assert.rejects(
    () =>
      service.updateDepartmentItemStatus(
        ORDER_ID,
        'drinks',
        ORDER_ITEM_ID,
        { status: 'ready' },
        actor('drinks_cashier'),
      ),
    (error: unknown) =>
      error instanceof AppError && error.code === 'ITEM_STATUS_UPDATE_FAILED',
  );

  assert.equal(rpcCalls.length, 1);
  assert.equal(rpcCalls[0].fn, 'update_department_item_status');
  assert.deepEqual(rpcCalls[0].params, {
    p_order_id: ORDER_ID,
    p_department: 'drinks',
    p_order_item_id: ORDER_ITEM_ID,
    p_actor_id: OTHER_WAITER_ID,
    p_next_status: 'ready',
  });
});

test('SupabaseOrderService rejects inactive or unavailable products before RPC', async () => {
  const { service, rpcCalls } = buildOrderServiceMock({
    products: [
      {
        id: BAKERY_PRODUCT_ID,
        name: 'Butter Cake',
        unit_price: '75.00',
        unit_of_measure: 'slice',
        is_active: false,
        is_available: true,
        category: { name: 'Cakes', department: 'bakery', is_active: true },
      },
    ],
  });

  await assert.rejects(
    () =>
      service.create(
        {
          idempotencyKey: 'idem-inactive-0001',
          tableReference: 'Table 3',
          items: [{ productId: BAKERY_PRODUCT_ID, quantity: 2 }],
        },
        actor('waiter', WAITER_ID),
      ),
    (error: unknown) =>
      error instanceof AppError &&
      error.statusCode === 409 &&
      error.code === 'ORDER_PRODUCT_UNAVAILABLE',
  );

  assert.equal(rpcCalls.length, 0);
});

test('SupabaseOrderService sends authoritative DB prices and department classification for mixed orders', async () => {
  const { service, rpcCalls, auditLogs } = buildOrderServiceMock({
    products: [
      {
        id: BAKERY_PRODUCT_ID,
        name: 'Butter Cake',
        unit_price: '75.00',
        unit_of_measure: 'slice',
        is_active: true,
        is_available: true,
        category: { name: 'Cakes', department: 'bakery', is_active: true },
      },
      {
        id: DRINKS_PRODUCT_ID,
        name: 'Cappuccino',
        unit_price: '90.00',
        unit_of_measure: 'cup',
        is_active: true,
        is_available: true,
        category: { name: 'Hot Drinks', department: 'drinks', is_active: true },
      },
    ],
  });

  const result = await service.create(
    {
      idempotencyKey: 'idem-mixed-0001',
      tableReference: 'Table 03',
      items: [
        { productId: BAKERY_PRODUCT_ID, quantity: 2, itemNote: 'Fresh' },
        { productId: DRINKS_PRODUCT_ID, quantity: 1 },
      ],
    },
    actor('waiter', WAITER_ID),
  );

  assert.equal(result.created, true);
  assert.equal(rpcCalls.length, 1);
  assert.equal(rpcCalls[0].fn, 'create_customer_order');
  const rpcItems = rpcCalls[0].params.p_items as Array<Record<string, unknown>>;
  assert.equal(rpcItems.length, 2);
  assert.equal(rpcItems[0].department, 'bakery');
  assert.equal(rpcItems[0].unit_price, 75);
  assert.equal(rpcItems[1].department, 'drinks');
  assert.equal(rpcItems[1].unit_price, 90);
  assert.equal(auditLogs.length, 1);
  assert.equal(auditLogs[0].action, 'order.created');
});

test('SupabaseOrderService skips duplicate audit log on idempotent replay', async () => {
  const { service, auditLogs } = buildOrderServiceMock({
    wasCreated: false,
    products: [
      {
        id: DRINKS_PRODUCT_ID,
        name: 'Mango Juice',
        unit_price: '80.00',
        unit_of_measure: 'glass',
        is_active: true,
        is_available: true,
        category: { name: 'Cold Drinks', department: 'drinks', is_active: true },
      },
    ],
  });

  const result = await service.create(
    {
      idempotencyKey: 'idem-replay-0001',
      tableReference: 'Table 03',
      items: [{ productId: DRINKS_PRODUCT_ID, quantity: 1 }],
    },
    actor('waiter', WAITER_ID),
  );

  assert.equal(result.created, false);
  assert.equal(auditLogs.length, 0);
});

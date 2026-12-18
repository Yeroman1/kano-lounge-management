import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';

import { errorHandler } from '../src/middleware/errorHandler';
import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import { createOrdersRouter } from '../src/modules/orders/orders.routes';
import {
  CancelOrderBody,
  CreateOrderBody,
  DepartmentQueueQuery,
  DepartmentStockQuery,
  DepartmentTransactionsQuery,
  IssueFulfillmentBody,
  ListOrdersQuery,
  UpdateFulfillmentBody,
  UpdateItemStatusBody,
} from '../src/modules/orders/orders.schemas';
import {
  CreateOrderResult,
  OrderService,
} from '../src/modules/orders/orders.service';
import {
  DepartmentQueuePage,
  DepartmentQueueTaskDto,
  DepartmentStockDto,
  DepartmentTransactionPage,
  IssueFulfillmentResultDto,
  OrderDepartment,
  OrderDto,
} from '../src/modules/orders/orders.types';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const ORDER_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';

function makeOrder(overrides: Partial<OrderDto> = {}): OrderDto {
  const now = new Date().toISOString();
  return {
    id: ORDER_ID,
    orderNumber: 'ORD-000123',
    waiterId: ACTOR_ID,
    waiterName: 'Waiter One',
    tableReference: 'Table 4',
    notes: null,
    status: 'open',
    totalAmount: 350,
    currency: 'ETB',
    createdAt: now,
    updatedAt: now,
    collectedAt: null,
    servedAt: null,
    cancelledAt: null,
    fulfillments: [
      {
        id: 'fulfillment-1',
        department: 'bakery',
        status: 'pending',
        handledById: null,
        handledByName: null,
        issuedAt: null,
        createdAt: now,
        updatedAt: now,
        items: [],
      },
    ],
    items: [],
    ...overrides,
  };
}

function makeTask(
  department: OrderDepartment = 'bakery',
): DepartmentQueueTaskDto {
  const order = makeOrder();
  const fulfillment = order.fulfillments[0];
  return {
    order: {
      id: order.id,
      orderNumber: order.orderNumber,
      waiterId: order.waiterId,
      waiterName: order.waiterName,
      tableReference: order.tableReference,
      notes: order.notes,
      status: order.status,
      totalAmount: order.totalAmount,
      currency: order.currency,
      createdAt: order.createdAt,
      updatedAt: order.updatedAt,
    },
    fulfillment: {
      ...fulfillment,
      department,
    },
  };
}

class FakeOrderService implements OrderService {
  lastCreate: CreateOrderBody | null = null;
  lastQuery: ListOrdersQuery | null = null;
  lastQueueQuery: DepartmentQueueQuery | null = null;
  lastFulfillmentDepartment: OrderDepartment | null = null;
  lastFulfillmentUpdate: UpdateFulfillmentBody | null = null;
  lastItemId: string | null = null;
  lastItemUpdate: UpdateItemStatusBody | null = null;
  lastStockQuery: DepartmentStockQuery | null = null;
  lastTransactionsQuery: DepartmentTransactionsQuery | null = null;
  lastIssue: IssueFulfillmentBody | null = null;
  lastCancel: CancelOrderBody | null = null;
  collectCalled = false;
  serveCalled = false;
  cancelCalled = false;
  createCreated = true;

  async list(
    _actor: AuthContext,
    query: ListOrdersQuery,
  ): Promise<{ orders: OrderDto[]; pagination: {
    page: number;
    pageSize: number;
    total: number;
    totalPages: number;
  } }> {
    this.lastQuery = query;
    return {
      orders: [makeOrder()],
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total: 1,
        totalPages: 1,
      },
    };
  }

  async getById(id: string): Promise<OrderDto> {
    return makeOrder({ id });
  }

  async create(input: CreateOrderBody): Promise<CreateOrderResult> {
    this.lastCreate = input;
    return {
      order: makeOrder({
        tableReference: input.tableReference ?? null,
        notes: input.notes ?? null,
        status: this.createCreated ? 'open' : 'open',
      }),
      created: this.createCreated,
    };
  }

  async collect(id: string): Promise<OrderDto> {
    this.collectCalled = true;
    return makeOrder({
      id,
      status: 'collected',
      collectedAt: new Date().toISOString(),
    });
  }

  async serve(id: string): Promise<OrderDto> {
    this.serveCalled = true;
    return makeOrder({
      id,
      status: 'served',
      collectedAt: new Date().toISOString(),
      servedAt: new Date().toISOString(),
    });
  }

  async cancel(
    id: string,
    input: CancelOrderBody,
  ): Promise<OrderDto> {
    this.cancelCalled = true;
    this.lastCancel = input;
    return makeOrder({
      id,
      status: 'cancelled',
      cancelledAt: new Date().toISOString(),
    });
  }

  async listDepartmentQueue(
    _actor: AuthContext,
    query: DepartmentQueueQuery,
  ): Promise<DepartmentQueuePage> {
    this.lastQueueQuery = query;
    return {
      tasks: [makeTask()],
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total: 1,
        totalPages: 1,
      },
    };
  }

  async updateFulfillmentStatus(
    _id: string,
    department: OrderDepartment,
    input: UpdateFulfillmentBody,
  ): Promise<DepartmentQueueTaskDto> {
    this.lastFulfillmentDepartment = department;
    this.lastFulfillmentUpdate = input;
    return makeTask(department);
  }

  async updateDepartmentItemStatus(
    _id: string,
    department: OrderDepartment,
    itemId: string,
    input: UpdateItemStatusBody,
  ): Promise<DepartmentQueueTaskDto> {
    this.lastFulfillmentDepartment = department;
    this.lastItemId = itemId;
    this.lastItemUpdate = input;
    return makeTask(department);
  }

  async issueDepartmentFulfillment(
    id: string,
    department: OrderDepartment,
    input: IssueFulfillmentBody,
  ): Promise<IssueFulfillmentResultDto> {
    this.lastIssue = input;
    const task = makeTask(department);
    return {
      issueId: 'issue-1',
      orderId: id,
      fulfillmentId: task.fulfillment.id,
      department,
      totalAmount: 100,
      currency: 'ETB',
      fulfillmentStatus: 'issued',
      idempotent: false,
      task,
    };
  }

  async getDepartmentTask(
    _id: string,
    department: OrderDepartment,
  ): Promise<DepartmentQueueTaskDto> {
    return makeTask(department);
  }

  async listDepartmentStock(
    _actor: AuthContext,
    query: DepartmentStockQuery,
  ): Promise<DepartmentStockDto[]> {
    this.lastStockQuery = query;
    return [
      {
        itemType: 'ingredient',
        id: PRODUCT_ID,
        name: 'Milk',
        department: query.department ?? 'drinks',
        unitOfMeasure: 'liter',
        quantityOnHand: 10,
        lowStockThreshold: 2,
        isLowStock: false,
      },
    ];
  }

  async listDepartmentTransactions(
    _actor: AuthContext,
    query: DepartmentTransactionsQuery,
  ): Promise<DepartmentTransactionPage> {
    this.lastTransactionsQuery = query;
    return {
      transactions: [],
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total: 0,
        totalPages: 0,
      },
    };
  }
}

function fakeAuth(role: UserRole): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: ACTOR_ID, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(role: UserRole, service: FakeOrderService): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/orders', createOrdersRouter(service, fakeAuth(role)));
  app.use(errorHandler);
  return app;
}

const validBody = {
  idempotencyKey: 'request-1234567890',
  tableReference: 'Table 4',
  notes: 'No cutlery',
  items: [{ productId: PRODUCT_ID, quantity: 2, itemNote: 'Warm' }],
};

test('waiter can create, list, read, collect, and serve orders', async () => {
  const service = new FakeOrderService();

  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const list = await fetch(
      `${baseUrl}/api/v1/orders?view=history&search=ORD&page=2&pageSize=5`,
    );
    assert.equal(list.status, 200);
    assert.equal(service.lastQuery?.view, 'history');
    assert.equal(service.lastQuery?.page, 2);

    const create = await fetch(`${baseUrl}/api/v1/orders`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(validBody),
    });
    assert.equal(create.status, 201);
    assert.equal(service.lastCreate?.items[0].quantity, 2);
    assert.equal(service.lastCreate?.items[0].itemNote, 'Warm');

    const detail = await fetch(`${baseUrl}/api/v1/orders/${ORDER_ID}`);
    assert.equal(detail.status, 200);

    const collect = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/collect`,
      { method: 'POST' },
    );
    assert.equal(collect.status, 200);
    assert.equal(service.collectCalled, true);

    const serve = await fetch(`${baseUrl}/api/v1/orders/${ORDER_ID}/serve`, {
      method: 'POST',
    });
    assert.equal(serve.status, 200);
    assert.equal(service.serveCalled, true);
  });
});

test('duplicate idempotent creation returns the existing order with 200', async () => {
  const service = new FakeOrderService();
  service.createCreated = false;

  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const create = await fetch(`${baseUrl}/api/v1/orders`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(validBody),
    });

    assert.equal(create.status, 200);
  });
});

test('admin can read orders but cannot create or change them', async () => {
  const service = new FakeOrderService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const list = await fetch(`${baseUrl}/api/v1/orders`);
    assert.equal(list.status, 200);

    const detail = await fetch(`${baseUrl}/api/v1/orders/${ORDER_ID}`);
    assert.equal(detail.status, 200);

    const create = await fetch(`${baseUrl}/api/v1/orders`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(validBody),
    });
    assert.equal(create.status, 403);

    const collect = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/collect`,
      { method: 'POST' },
    );
    assert.equal(collect.status, 403);
  });
});

test('cashiers cannot access waiter order endpoints in Phase 7', async () => {
  for (const role of ['bakery_cashier', 'drinks_cashier'] as UserRole[]) {
    const service = new FakeOrderService();

    await withServer(buildApp(role, service), async (baseUrl) => {
      const list = await fetch(`${baseUrl}/api/v1/orders`);
      assert.equal(list.status, 403);

      const create = await fetch(`${baseUrl}/api/v1/orders`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(validBody),
      });
      assert.equal(create.status, 403);
    });
  }
});

test('cashiers can read their department queue but waiters cannot', async () => {
  for (const role of ['bakery_cashier', 'drinks_cashier'] as UserRole[]) {
    const service = new FakeOrderService();

    await withServer(buildApp(role, service), async (baseUrl) => {
      const queue = await fetch(
        `${baseUrl}/api/v1/orders/department/queue?status=pending&page=1&pageSize=10`,
      );
      assert.equal(queue.status, 200);
      assert.equal(service.lastQueueQuery?.status, 'pending');
      assert.equal(service.lastQueueQuery?.page, 1);

      const create = await fetch(`${baseUrl}/api/v1/orders`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(validBody),
      });
      assert.equal(create.status, 403);
    });
  }

  const service = new FakeOrderService();
  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const queue = await fetch(`${baseUrl}/api/v1/orders/department/queue`);
    assert.equal(queue.status, 403);
  });
});

test('cashiers update fulfillment status and waiters cannot', async () => {
  const cashierService = new FakeOrderService();
  await withServer(buildApp('bakery_cashier', cashierService), async (baseUrl) => {
    const update = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/bakery`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'preparing' }),
      },
    );
    assert.equal(update.status, 200);
    assert.equal(cashierService.lastFulfillmentDepartment, 'bakery');
    assert.equal(cashierService.lastFulfillmentUpdate?.status, 'preparing');

    const invalidDepartment = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/front-desk`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'preparing' }),
      },
    );
    assert.equal(invalidDepartment.status, 400);

    const invalidStatus = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/bakery`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'issued' }),
      },
    );
    assert.equal(invalidStatus.status, 400);
  });

  const waiterService = new FakeOrderService();
  await withServer(buildApp('waiter', waiterService), async (baseUrl) => {
    const update = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/bakery`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'preparing' }),
      },
    );
    assert.equal(update.status, 403);
  });
});

test('drinks cashiers can update individual drink items', async () => {
  const service = new FakeOrderService();

  await withServer(buildApp('drinks_cashier', service), async (baseUrl) => {
    const itemId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
    const update = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/drinks/items/${itemId}`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'preparing' }),
      },
    );

    assert.equal(update.status, 200);
    assert.equal(service.lastFulfillmentDepartment, 'drinks');
    assert.equal(service.lastItemId, itemId);
    assert.equal(service.lastItemUpdate?.status, 'preparing');

    const invalidStatus = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/drinks/items/${itemId}`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'issued' }),
      },
    );
    assert.equal(invalidStatus.status, 400);
  });
});

test('admins can read department operations but cannot change them', async () => {
  const service = new FakeOrderService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const queue = await fetch(
      `${baseUrl}/api/v1/orders/department/queue?department=drinks`,
    );
    assert.equal(queue.status, 200);
    assert.equal(service.lastQueueQuery?.department, 'drinks');

    const stock = await fetch(
      `${baseUrl}/api/v1/orders/department/stock?department=drinks`,
    );
    assert.equal(stock.status, 200);
    assert.equal(service.lastStockQuery?.department, 'drinks');

    const transactions = await fetch(
      `${baseUrl}/api/v1/orders/department/transactions?department=drinks`,
    );
    assert.equal(transactions.status, 200);
    assert.equal(service.lastTransactionsQuery?.department, 'drinks');

    const update = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/drinks`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ status: 'preparing' }),
      },
    );
    assert.equal(update.status, 403);

    const issue = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/fulfillments/drinks/issues`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          idempotencyKey: 'issue-1234567890',
          items: [
            {
              orderItemId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
              quantity: 1,
            },
          ],
        }),
      },
    );
    assert.equal(issue.status, 403);
  });
});

test('waiters can cancel their own open orders but not through other roles', async () => {
  const waiterService = new FakeOrderService();
  await withServer(buildApp('waiter', waiterService), async (baseUrl) => {
    const cancel = await fetch(`${baseUrl}/api/v1/orders/${ORDER_ID}/cancel`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ reason: 'Customer left' }),
    });
    assert.equal(cancel.status, 200);
    assert.equal(waiterService.cancelCalled, true);
    assert.equal(waiterService.lastCancel?.reason, 'Customer left');

    const tooLong = await fetch(
      `${baseUrl}/api/v1/orders/${ORDER_ID}/cancel`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ reason: 'x'.repeat(501) }),
      },
    );
    assert.equal(tooLong.status, 400);
  });

  const adminService = new FakeOrderService();
  await withServer(buildApp('admin', adminService), async (baseUrl) => {
    const cancel = await fetch(`${baseUrl}/api/v1/orders/${ORDER_ID}/cancel`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({}),
    });
    assert.equal(cancel.status, 403);
  });
});

test('order creation validates the request body', async () => {
  const service = new FakeOrderService();

  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/orders`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        idempotencyKey: 'short',
        items: [],
      }),
    });

    assert.equal(response.status, 400);
    assert.equal(service.lastCreate, null);
  });
});

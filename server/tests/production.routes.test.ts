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
import {
  AuthContext,
  UserRole,
} from '../src/modules/auth/auth.service';
import {
  CancelBatchBody,
  CompleteBatchBody,
  CreateBatchBody,
  ListBatchesQuery,
  SaveConsumptionsBody,
  UpdateBatchBody,
} from '../src/modules/production/production.schemas';
import { createProductionBatchesRouter } from '../src/modules/production/production.routes';
import {
  ListBatchesResult,
  ProductionService,
} from '../src/modules/production/production.service';
import {
  ProductionBatchDto,
} from '../src/modules/production/production.types';
import { StockMovementDto } from '../src/modules/inventory/inventory.types';
import { rpcErrorToAppError } from '../src/utils/rpcError';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const BATCH_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';
const INGREDIENT_ID = '55555555-5555-4555-8555-555555555555';

function makeBatch(
  overrides: Partial<ProductionBatchDto> = {},
): ProductionBatchDto {
  const now = new Date().toISOString();
  return {
    id: BATCH_ID,
    batchCode: 'BATCH-000001',
    productId: PRODUCT_ID,
    productName: 'Fresh Bread',
    productUnitOfMeasure: 'unit',
    bakerId: ACTOR_ID,
    bakerName: 'Baker One',
    plannedQuantity: 10,
    actualQuantity: 9,
    wastageQuantity: 1,
    status: 'draft',
    notes: null,
    producedAt: now,
    startedAt: null,
    completedAt: null,
    completedByName: null,
    recipeVersionId: null,
    consumptions: [],
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

class FakeProductionService implements ProductionService {
  public lastCreate: CreateBatchBody | null = null;
  public lastComplete: CompleteBatchBody | null = null;
  public lastConsumptions: SaveConsumptionsBody | null = null;
  public started = false;

  async list(
    _actor: AuthContext,
    query: ListBatchesQuery,
  ): Promise<ListBatchesResult> {
    return {
      batches: [makeBatch()],
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total: 1,
        totalPages: 1,
      },
    };
  }

  async getById(id: string): Promise<ProductionBatchDto> {
    return makeBatch({ id });
  }

  async create(input: CreateBatchBody): Promise<ProductionBatchDto> {
    this.lastCreate = input;
    return makeBatch({
      productId: input.productId,
      plannedQuantity: input.plannedQuantity,
      recipeVersionId: input.recipeVersionId ?? null,
    });
  }

  async update(id: string, input: UpdateBatchBody): Promise<ProductionBatchDto> {
    return makeBatch({
      id,
      plannedQuantity: input.plannedQuantity ?? 10,
    });
  }

  async start(id: string): Promise<ProductionBatchDto> {
    this.started = true;
    return makeBatch({ id, status: 'in_progress' });
  }

  async saveConsumptions(
    id: string,
    input: SaveConsumptionsBody,
  ): Promise<ProductionBatchDto> {
    this.lastConsumptions = input;
    return makeBatch({
      id,
      consumptions: input.items.map((item, index) => ({
        id: `consumption-${index}`,
        ingredientId: item.ingredientId,
        ingredientName: 'Bread Flour',
        unitOfMeasure: 'kg',
        quantityUsed: item.quantityUsed,
      })),
    });
  }

  async complete(
    id: string,
    input: CompleteBatchBody,
  ): Promise<ProductionBatchDto> {
    this.lastComplete = input;
    return makeBatch({
      id,
      status: 'completed',
      actualQuantity: input.actualQuantity,
      wastageQuantity: input.wastageQuantity ?? 0,
    });
  }

  async cancel(
    id: string,
    _input: CancelBatchBody,
  ): Promise<ProductionBatchDto> {
    return makeBatch({ id, status: 'cancelled' });
  }

  async listMovements(): Promise<StockMovementDto[]> {
    return [];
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

function buildApp(role: UserRole, service: FakeProductionService): Express {
  const app = express();
  app.use(express.json());
  app.use(
    '/api/v1/production/batches',
    createProductionBatchesRouter(service, fakeAuth(role)),
  );
  app.use(errorHandler);
  return app;
}

test('admin and baker can read production batches', async () => {
  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeProductionService()),
      async (baseUrl) => {
        const list = await fetch(`${baseUrl}/api/v1/production/batches`);
        assert.equal(list.status, 200);

        const detail = await fetch(
          `${baseUrl}/api/v1/production/batches/${BATCH_ID}`,
        );
        assert.equal(detail.status, 200);

        const movements = await fetch(
          `${baseUrl}/api/v1/production/batches/${BATCH_ID}/movements`,
        );
        assert.equal(movements.status, 200);
      },
    );
  }
});

test('only baker can create and progress production batches', async () => {
  const service = new FakeProductionService();

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const create = await fetch(`${baseUrl}/api/v1/production/batches`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        productId: PRODUCT_ID,
        plannedQuantity: 10,
      }),
    });
    assert.equal(create.status, 201);
    assert.equal(service.lastCreate?.plannedQuantity, 10);

    const start = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/start`,
      { method: 'POST' },
    );
    assert.equal(start.status, 200);
    assert.equal(service.started, true);

    const consumptions = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/consumptions`,
      {
        method: 'PUT',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          items: [{ ingredientId: INGREDIENT_ID, quantityUsed: 2.5 }],
        }),
      },
    );
    assert.equal(consumptions.status, 200);
    assert.equal(service.lastConsumptions?.items[0].quantityUsed, 2.5);

    const complete = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/complete`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ actualQuantity: 9, wastageQuantity: 1 }),
      },
    );
    assert.equal(complete.status, 200);
    assert.equal(service.lastComplete?.actualQuantity, 9);

    const cancel = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/cancel`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ reason: 'Oven failure' }),
      },
    );
    assert.equal(cancel.status, 200);
  });

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const responses = await Promise.all([
      fetch(`${baseUrl}/api/v1/production/batches`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          productId: PRODUCT_ID,
          plannedQuantity: 10,
        }),
      }),
      fetch(`${baseUrl}/api/v1/production/batches/${BATCH_ID}/start`, {
        method: 'POST',
      }),
      fetch(`${baseUrl}/api/v1/production/batches/${BATCH_ID}/complete`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ actualQuantity: 9 }),
      }),
    ]);

    for (const response of responses) {
      assert.equal(response.status, 403);
    }
  });
});

test('cashiers and waiters cannot access production batches', async () => {
  for (const role of [
    'bakery_cashier',
    'drinks_cashier',
    'waiter',
  ] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeProductionService()),
      async (baseUrl) => {
        const list = await fetch(`${baseUrl}/api/v1/production/batches`);
        assert.equal(list.status, 403);

        const create = await fetch(
          `${baseUrl}/api/v1/production/batches`,
          {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({
              productId: PRODUCT_ID,
              plannedQuantity: 10,
            }),
          },
        );
        assert.equal(create.status, 403);
      },
    );
  }
});

test('baker can update an owned draft batch', async () => {
  const service = new FakeProductionService();

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ plannedQuantity: 12, notes: 'Second tray' }),
      },
    );

    assert.equal(response.status, 200);
    const payload = (await response.json()) as {
      batch: { plannedQuantity: number };
    };
    assert.equal(payload.batch.plannedQuantity, 12);
  });
});

test('rpc errors map database failures to safe client errors', () => {
  assert.equal(
    rpcErrorToAppError(
      { code: '22P02', message: 'invalid input syntax for type uuid' },
      'FALLBACK',
      'fallback',
    ).statusCode,
    400,
  );
  assert.equal(
    rpcErrorToAppError(
      { code: '23503', message: 'foreign key violation' },
      'FALLBACK',
      'fallback',
    ).statusCode,
    409,
  );
  assert.equal(
    rpcErrorToAppError(
      { code: '23514', message: 'check constraint violated' },
      'FALLBACK',
      'fallback',
    ).statusCode,
    409,
  );
  assert.equal(
    rpcErrorToAppError(
      { code: 'P0001', message: 'Insufficient stock for ingredient.' },
      'FALLBACK',
      'fallback',
    ).code,
    'INSUFFICIENT_STOCK',
  );
});

test('production payloads and ids are validated before the service', async () => {
  const service = new FakeProductionService();

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const zeroPlan = await fetch(`${baseUrl}/api/v1/production/batches`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ productId: PRODUCT_ID, plannedQuantity: 0 }),
    });
    assert.equal(zeroPlan.status, 400);
    assert.equal(service.lastCreate, null);

    const missingActual = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/complete`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ wastageQuantity: 0 }),
      },
    );
    assert.equal(missingActual.status, 400);

    const wastageExceedsActual = await fetch(
      `${baseUrl}/api/v1/production/batches/${BATCH_ID}/complete`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ actualQuantity: 2, wastageQuantity: 3 }),
      },
    );
    assert.equal(wastageExceedsActual.status, 400);
    assert.equal(service.lastComplete, null);

    const badId = await fetch(
      `${baseUrl}/api/v1/production/batches/not-a-uuid/start`,
      { method: 'POST' },
    );
    assert.equal(badId.status, 400);
  });
});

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
  USER_ROLES,
  UserRole,
} from '../src/modules/auth/auth.service';
import {
  createIngredientsRouter,
  createProductStockRouter,
} from '../src/modules/inventory/inventory.routes';
import {
  CreateIngredientBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  ListIngredientsQuerySchema,
  ProductStockAdjustmentBody,
  UpdateIngredientBody,
} from '../src/modules/inventory/inventory.schemas';
import { InventoryService } from '../src/modules/inventory/inventory.service';
import {
  IngredientDto,
  ProductStockDto,
  StockMovementDto,
} from '../src/modules/inventory/inventory.types';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const INGREDIENT_ID = '55555555-5555-4555-8555-555555555555';
const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';

function makeIngredient(overrides: Partial<IngredientDto> = {}): IngredientDto {
  const now = new Date().toISOString();
  return {
    id: INGREDIENT_ID,
    name: 'Bread Flour',
    departmentScope: 'bakery',
    unitOfMeasure: 'kg',
    lowStockThreshold: 5,
    isActive: true,
    quantityOnHand: 20,
    isLowStock: false,
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

function makeProductStock(
  overrides: Partial<ProductStockDto> = {},
): ProductStockDto {
  return {
    productId: PRODUCT_ID,
    name: 'Fresh Bread',
    categoryName: 'Bread',
    unitOfMeasure: 'unit',
    quantityOnHand: 12,
    lowStockThreshold: 5,
    isLowStock: false,
    isActive: true,
    updatedAt: new Date().toISOString(),
    ...overrides,
  };
}

class FakeInventoryService implements InventoryService {
  public lastQuery: ListIngredientsQuerySchema | null = null;
  public lastCreate: CreateIngredientBody | null = null;
  public lastPurchase: IngredientPurchaseBody | null = null;
  public lastAdjustment: IngredientAdjustmentBody | null = null;
  public lastProductAdjustment: ProductStockAdjustmentBody | null = null;

  async list(
    _actor: AuthContext,
    query: ListIngredientsQuerySchema,
  ): Promise<IngredientDto[]> {
    this.lastQuery = query;
    return [makeIngredient()];
  }

  async getById(id: string): Promise<IngredientDto> {
    return makeIngredient({ id });
  }

  async create(input: CreateIngredientBody): Promise<IngredientDto> {
    this.lastCreate = input;
    return makeIngredient({
      name: input.name,
      departmentScope: input.departmentScope,
      unitOfMeasure: input.unitOfMeasure,
      lowStockThreshold: input.lowStockThreshold ?? 0,
    });
  }

  async update(id: string, input: UpdateIngredientBody): Promise<IngredientDto> {
    return makeIngredient({ id, name: input.name ?? 'Bread Flour' });
  }

  async setStatus(
    id: string,
    input: IngredientStatusBody,
  ): Promise<IngredientDto> {
    return makeIngredient({ id, isActive: input.isActive });
  }

  async recordPurchase(
    id: string,
    input: IngredientPurchaseBody,
  ): Promise<IngredientDto> {
    this.lastPurchase = input;
    return makeIngredient({ id, quantityOnHand: 30 });
  }

  async adjustStock(
    id: string,
    input: IngredientAdjustmentBody,
  ): Promise<IngredientDto> {
    this.lastAdjustment = input;
    return makeIngredient({ id, quantityOnHand: input.newQuantity });
  }

  async listMovements(): Promise<StockMovementDto[]> {
    return [];
  }

  async listProductStock(): Promise<ProductStockDto[]> {
    return [makeProductStock()];
  }

  async adjustProductStock(
    productId: string,
    input: ProductStockAdjustmentBody,
  ): Promise<ProductStockDto> {
    this.lastProductAdjustment = input;
    return makeProductStock({
      productId,
      quantityOnHand: input.newQuantity,
    });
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

function buildApp(role: UserRole, service: FakeInventoryService): Express {
  const app = express();
  app.use(express.json());
  app.use(
    '/api/v1/ingredients',
    createIngredientsRouter(service, fakeAuth(role)),
  );
  app.use(
    '/api/v1/product-stock',
    createProductStockRouter(service, fakeAuth(role)),
  );
  app.use(errorHandler);
  return app;
}

test('admin and baker can read ingredients; other roles are denied', async () => {
  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeInventoryService()),
      async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/ingredients`);
        assert.equal(response.status, 200, `role ${role} should read ingredients`);
      },
    );
  }

  for (const role of ['bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeInventoryService()),
      async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/ingredients`);
        assert.equal(response.status, 403, `role ${role} must not read ingredients`);
      },
    );
  }
});

test('only admin can create, update, purchase, or adjust ingredients', async () => {
  const service = new FakeInventoryService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const create = await fetch(`${baseUrl}/api/v1/ingredients`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        name: 'Sugar',
        departmentScope: 'bakery',
        unitOfMeasure: 'kg',
      }),
    });
    assert.equal(create.status, 201);
    assert.equal(service.lastCreate?.name, 'Sugar');

    const purchase = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/purchases`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ quantity: 10 }),
      },
    );
    assert.equal(purchase.status, 200);
    assert.equal(service.lastPurchase?.quantity, 10);

    const adjustment = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 7.5, reason: 'Physical count' }),
      },
    );
    assert.equal(adjustment.status, 200);
    assert.equal(service.lastAdjustment?.newQuantity, 7.5);
  });

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const responses = await Promise.all([
      fetch(`${baseUrl}/api/v1/ingredients`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          name: 'Sugar',
          departmentScope: 'bakery',
          unitOfMeasure: 'kg',
        }),
      }),
      fetch(`${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}`, {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ name: 'Sugar' }),
      }),
      fetch(`${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/purchases`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ quantity: 10 }),
      }),
      fetch(`${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/adjustments`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 5, reason: 'Count' }),
      }),
    ]);

    for (const response of responses) {
      assert.equal(response.status, 403);
    }
  });
});

test('finished bakery stock reads are scoped and adjustments are admin-only', async () => {
  for (const role of ['admin', 'baker', 'bakery_cashier'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeInventoryService()),
      async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/product-stock`);
        assert.equal(response.status, 200);
      },
    );
  }

  for (const role of ['drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeInventoryService()),
      async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/product-stock`);
        assert.equal(response.status, 403);
      },
    );
  }

  const service = new FakeInventoryService();
  await withServer(buildApp('admin', service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/product-stock/${PRODUCT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 3, reason: 'Count' }),
      },
    );
    assert.equal(response.status, 200);
    assert.equal(service.lastProductAdjustment?.newQuantity, 3);
  });

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/product-stock/${PRODUCT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 3, reason: 'Count' }),
      },
    );
    assert.equal(response.status, 403);
  });
});

test('invalid ingredient payloads and ids are rejected before the service', async () => {
  const service = new FakeInventoryService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const badQuantity = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/purchases`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ quantity: 0 }),
      },
    );
    assert.equal(badQuantity.status, 400);
    assert.equal(service.lastPurchase, null);

    const badId = await fetch(
      `${baseUrl}/api/v1/ingredients/not-a-uuid/purchases`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ quantity: 1 }),
      },
    );
    assert.equal(badId.status, 400);

    const missingReason = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 2 }),
      },
    );
    assert.equal(missingReason.status, 400);
  });
});

test('every role without a route is denied consistently', async () => {
  for (const role of USER_ROLES) {
    await withServer(
      buildApp(role, new FakeInventoryService()),
      async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/ingredients`);
        if (role === 'admin' || role === 'baker') {
          assert.equal(response.status, 200);
        } else {
          assert.equal(response.status, 403);
        }
      },
    );
  }
});

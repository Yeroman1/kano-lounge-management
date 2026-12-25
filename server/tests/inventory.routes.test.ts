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
  createInventoryCategoriesRouter,
  createInventoryRouter,
  createProductStockRouter,
} from '../src/modules/inventory/inventory.routes';
import {
  CreateIngredientBody,
  CreateInventoryCategoryBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  ListAllMovementsQuery,
  ListIngredientsQuerySchema,
  ListInventoryCategoriesQuery,
  ListReceiptsQuery,
  LowStockQuery,
  ProductStockAdjustmentBody,
  RecordInventoryAdjustmentBody,
  RecordReceiptBody,
  ReverseMovementBody,
  UpdateIngredientBody,
  UpdateInventoryCategoryBody,
  InventoryCategoryStatusBody,
} from '../src/modules/inventory/inventory.schemas';
import {
  IngredientAdjustmentResult,
  InventoryService,
  ProductStockAdjustmentResult,
  ReceiptResult,
} from '../src/modules/inventory/inventory.service';
import {
  CategoryDto,
  IngredientDto,
  InventorySummaryDto,
  LowStockAlertDto,
  ProductStockDto,
  ReceiptOperationResultDto,
  ReversalOperationResultDto,
  StockMovementDto,
  StockOperationResultDto,
  StockReceiptDto,
  StockValuationDto,
} from '../src/modules/inventory/inventory.types';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const INGREDIENT_ID = '55555555-5555-4555-8555-555555555555';
const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';
const CATEGORY_ID = '77777777-7777-4777-8777-777777777777';
const MOVEMENT_ID = '88888888-8888-4888-8888-888888888888';
const IDEMPOTENCY_KEY = 'test-idempotency-key-0001';

function makeIngredient(overrides: Partial<IngredientDto> = {}): IngredientDto {
  const now = new Date().toISOString();
  return {
    id: INGREDIENT_ID,
    name: 'Bread Flour',
    departmentScope: 'bakery',
    categoryId: null,
    categoryName: null,
    unitOfMeasure: 'kg',
    lowStockThreshold: 5,
    isActive: true,
    quantityOnHand: 20,
    isLowStock: false,
    latestUnitCostEtb: 90,
    averageUnitCostEtb: 88,
    stockValueEtb: 1760,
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
    unitOfMeasure: 'piece',
    quantityOnHand: 12,
    lowStockThreshold: 5,
    isLowStock: false,
    isActive: true,
    updatedAt: new Date().toISOString(),
    ...overrides,
  };
}

function makeCategory(overrides: Partial<CategoryDto> = {}): CategoryDto {
  const now = new Date().toISOString();
  return {
    id: CATEGORY_ID,
    name: 'Dry Goods',
    departmentScope: 'bakery',
    description: null,
    sortOrder: 0,
    isActive: true,
    itemCount: 1,
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

function makeMovement(overrides: Partial<StockMovementDto> = {}): StockMovementDto {
  return {
    id: MOVEMENT_ID,
    itemType: 'ingredient',
    itemId: INGREDIENT_ID,
    itemName: 'Bread Flour',
    unitOfMeasure: 'kg',
    movementType: 'purchase_in',
    quantityDelta: 5,
    previousBalance: 15,
    balanceAfter: 20,
    inputQuantity: 5,
    inputUnit: 'kg',
    unitCostEtb: 90,
    totalCostEtb: 450,
    referenceType: 'stock_receipt',
    referenceId: 'receipt-id',
    relatedMovementId: null,
    reason: null,
    recordedByName: 'Admin User',
    isReversible: true,
    createdAt: new Date().toISOString(),
    ...overrides,
  };
}

function makeReceipt(overrides: Partial<StockReceiptDto> = {}): StockReceiptDto {
  return {
    id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    ingredientId: INGREDIENT_ID,
    ingredientName: 'Bread Flour',
    quantityReceived: 5,
    unitOfMeasure: 'kg',
    baseQuantity: 5,
    ingredientUnit: 'kg',
    supplierName: null,
    totalCostEtb: 450,
    unitCostEtb: 90,
    receivedAt: new Date().toISOString(),
    deliveryReference: null,
    isPartialDelivery: false,
    notes: null,
    receivedByName: 'Admin User',
    createdAt: new Date().toISOString(),
    ...overrides,
  };
}

function makeAlert(overrides: Partial<LowStockAlertDto> = {}): LowStockAlertDto {
  return {
    id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    itemType: 'ingredient',
    itemId: INGREDIENT_ID,
    itemName: 'Bread Flour',
    unitOfMeasure: 'kg',
    status: 'active',
    currentQuantity: 3,
    thresholdQuantity: 5,
    triggeredAt: new Date().toISOString(),
    resolvedAt: null,
    updatedAt: new Date().toISOString(),
    ...overrides,
  };
}

function makeOperation(
  targetType: 'ingredient' | 'product' = 'ingredient',
): StockOperationResultDto {
  return {
    movementId: MOVEMENT_ID,
    targetType,
    targetId: targetType === 'ingredient' ? INGREDIENT_ID : PRODUCT_ID,
    quantityOnHand: 7,
    changed: true,
    replayed: false,
  };
}

class FakeInventoryService implements InventoryService {
  public lastQuery: ListIngredientsQuerySchema | null = null;
  public lastCreate: CreateIngredientBody | null = null;
  public lastPurchase: IngredientPurchaseBody | null = null;
  public lastAdjustment: IngredientAdjustmentBody | null = null;
  public lastProductAdjustment: ProductStockAdjustmentBody | null = null;
  public lastCategoryCreate: CreateInventoryCategoryBody | null = null;
  public lastCategoryUpdate: UpdateInventoryCategoryBody | null = null;
  public lastReceipt: RecordReceiptBody | null = null;
  public lastIngredientAdjustment: RecordInventoryAdjustmentBody | null = null;
  public lastDetailedProductAdjustment: RecordInventoryAdjustmentBody | null = null;
  public lastReverse: ReverseMovementBody | null = null;
  public replayReceipt = false;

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
      categoryId: input.categoryId ?? null,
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
    return [makeMovement()];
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

  async listCategories(
    _actor: AuthContext,
    _query: ListInventoryCategoriesQuery,
  ): Promise<CategoryDto[]> {
    return [makeCategory()];
  }

  async createCategory(
    input: CreateInventoryCategoryBody,
  ): Promise<CategoryDto> {
    this.lastCategoryCreate = input;
    return makeCategory({ name: input.name, departmentScope: input.departmentScope });
  }

  async updateCategory(
    id: string,
    input: UpdateInventoryCategoryBody,
  ): Promise<CategoryDto> {
    this.lastCategoryUpdate = input;
    return makeCategory({ id, name: input.name ?? 'Dry Goods' });
  }

  async setCategoryStatus(
    id: string,
    input: InventoryCategoryStatusBody,
  ): Promise<CategoryDto> {
    return makeCategory({ id, isActive: input.isActive });
  }

  async recordReceipt(
    id: string,
    input: RecordReceiptBody,
  ): Promise<ReceiptResult> {
    this.lastReceipt = input;
    return {
      receipt: makeReceipt({ ingredientId: id }),
      ingredient: makeIngredient({ id, quantityOnHand: 25 }),
      replayed: this.replayReceipt,
    };
  }

  async listReceipts(
    _actor: AuthContext,
    _query: ListReceiptsQuery,
  ): Promise<StockReceiptDto[]> {
    return [makeReceipt()];
  }

  async adjustIngredient(
    id: string,
    input: RecordInventoryAdjustmentBody,
  ): Promise<IngredientAdjustmentResult> {
    this.lastIngredientAdjustment = input;
    return {
      ingredient: makeIngredient({ id }),
      operation: makeOperation('ingredient'),
    };
  }

  async adjustProductStockDetailed(
    productId: string,
    input: RecordInventoryAdjustmentBody,
  ): Promise<ProductStockAdjustmentResult> {
    this.lastDetailedProductAdjustment = input;
    return {
      productStock: makeProductStock({ productId }),
      operation: makeOperation('product'),
    };
  }

  async listAllMovements(
    _actor: AuthContext,
    _query: ListAllMovementsQuery,
  ): Promise<StockMovementDto[]> {
    return [makeMovement()];
  }

  async reverseMovement(
    movementId: string,
    input: ReverseMovementBody,
  ): Promise<ReversalOperationResultDto> {
    this.lastReverse = input;
    return {
      movementId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
      reversedMovementId: movementId,
      targetType: 'ingredient',
      targetId: INGREDIENT_ID,
      quantityOnHand: 15,
      replayed: false,
    };
  }

  async listLowStock(
    _actor: AuthContext,
    _query: LowStockQuery,
  ): Promise<LowStockAlertDto[]> {
    return [makeAlert()];
  }

  async getValuation(): Promise<StockValuationDto> {
    return {
      totalItems: 1,
      itemsWithCost: 1,
      itemsMissingCost: 0,
      totalValueEtb: 1760,
      items: [
        {
          itemType: 'ingredient',
          itemId: INGREDIENT_ID,
          name: 'Bread Flour',
          unitOfMeasure: 'kg',
          quantityOnHand: 20,
          unitCostEtb: 88,
          valueEtb: 1760,
          costSource: 'average',
        },
      ],
    };
  }

  async getSummary(): Promise<InventorySummaryDto> {
    return {
      totalIngredients: 1,
      activeIngredients: 1,
      totalFinishedProducts: 1,
      lowStockIngredients: 0,
      lowStockProducts: 0,
      activeAlerts: 0,
      totalCategories: 1,
      totalValuationEtb: 1760,
      recentMovements: [makeMovement()],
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
  app.use(
    '/api/v1/inventory/categories',
    createInventoryCategoriesRouter(service, fakeAuth(role)),
  );
  app.use('/api/v1/inventory', createInventoryRouter(service, fakeAuth(role)));
  app.use(errorHandler);
  return app;
}

test('admin and baker can read ingredients; other roles are denied', async () => {
  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(buildApp(role, new FakeInventoryService()), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/ingredients`);
      assert.equal(response.status, 200, `role ${role} should read ingredients`);
    });
  }

  for (const role of ['bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(buildApp(role, new FakeInventoryService()), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/ingredients`);
      assert.equal(response.status, 403, `role ${role} must not read ingredients`);
    });
  }
});

test('only admin can create, update, purchase, receive, or adjust ingredients', async () => {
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

    const receipt = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/receipts`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          quantity: 5,
          supplierName: 'Kano Supplies',
          totalCostEtb: 450,
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(receipt.status, 201);
    assert.equal(service.lastReceipt?.quantity, 5);

    service.replayReceipt = true;
    const replay = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/receipts`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          quantity: 5,
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(replay.status, 200);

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

    const phase10Adjustment = await fetch(
      `${baseUrl}/api/v1/inventory/ingredients/${INGREDIENT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'delta',
          movementType: 'wastage',
          quantity: 1.5,
          reason: 'Damaged bag',
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(phase10Adjustment.status, 200);
    assert.equal(service.lastIngredientAdjustment?.movementType, 'wastage');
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
      fetch(`${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/receipts`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          quantity: 10,
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      }),
      fetch(`${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/adjustments`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ newQuantity: 5, reason: 'Count' }),
      }),
      fetch(
        `${baseUrl}/api/v1/inventory/ingredients/${INGREDIENT_ID}/adjustments`,
        {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({
            mode: 'set',
            movementType: 'adjustment',
            quantity: 5,
            reason: 'Count',
            idempotencyKey: IDEMPOTENCY_KEY,
          }),
        },
      ),
    ]);

    for (const response of responses) {
      assert.equal(response.status, 403);
    }
  });
});

test('finished bakery stock reads are scoped and adjustments are admin-only', async () => {
  for (const role of ['admin', 'baker', 'bakery_cashier'] as UserRole[]) {
    await withServer(buildApp(role, new FakeInventoryService()), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/product-stock`);
      assert.equal(response.status, 200);
    });
  }

  for (const role of ['drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(buildApp(role, new FakeInventoryService()), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/product-stock`);
      assert.equal(response.status, 403);
    });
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

    const detailed = await fetch(
      `${baseUrl}/api/v1/inventory/product-stock/${PRODUCT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'set',
          movementType: 'adjustment',
          quantity: 2,
          reason: 'Stock count',
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(detailed.status, 200);
    assert.equal(service.lastDetailedProductAdjustment?.quantity, 2);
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

test('inventory categories support admin CRUD and restricted reads', async () => {
  const service = new FakeInventoryService();

  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/inventory/categories`);
      assert.equal(response.status, 200);
    });
  }

  for (const role of ['bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/inventory/categories`);
      assert.equal(response.status, 403);
    });
  }

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const created = await fetch(`${baseUrl}/api/v1/inventory/categories`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        name: 'Dry Goods',
        departmentScope: 'bakery',
        description: 'Flour and sugar',
      }),
    });
    assert.equal(created.status, 201);
    assert.equal(service.lastCategoryCreate?.name, 'Dry Goods');

    const updated = await fetch(
      `${baseUrl}/api/v1/inventory/categories/${CATEGORY_ID}`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ name: 'Pantry' }),
      },
    );
    assert.equal(updated.status, 200);
    assert.equal(service.lastCategoryUpdate?.name, 'Pantry');

    const status = await fetch(
      `${baseUrl}/api/v1/inventory/categories/${CATEGORY_ID}/status`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ isActive: false }),
      },
    );
    assert.equal(status.status, 200);
  });

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/inventory/categories`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name: 'New', departmentScope: 'bakery' }),
    });
    assert.equal(response.status, 403);
  });
});

test('Phase 10 reporting endpoints enforce least privilege', async () => {
  const service = new FakeInventoryService();

  for (const path of ['/summary', '/valuation', '/receipts']) {
    for (const role of ['admin', 'baker', 'bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
      await withServer(buildApp(role, service), async (baseUrl) => {
        const response = await fetch(`${baseUrl}/api/v1/inventory${path}`);
        assert.equal(
          response.status,
          role === 'admin' ? 200 : 403,
          `${role} access to ${path}`,
        );
      });
    }
  }

  for (const role of ['admin', 'baker', 'bakery_cashier', 'drinks_cashier'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/inventory/low-stock`);
      assert.equal(response.status, 200);
    });
  }
  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/inventory/low-stock`);
    assert.equal(response.status, 403);
  });
});

test('movement history allows admin/baker and reversals are admin-only', async () => {
  const service = new FakeInventoryService();

  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/inventory/movements`);
      assert.equal(response.status, 200);
    });
  }

  for (const role of ['bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/inventory/movements`);
      assert.equal(response.status, 403);
    });
  }

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/inventory/movements/${MOVEMENT_ID}/reverse`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          reason: 'Incorrect entry',
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(response.status, 200);
    assert.equal(service.lastReverse?.reason, 'Incorrect entry');
  });

  for (const role of ['baker', 'bakery_cashier', 'drinks_cashier', 'waiter'] as UserRole[]) {
    await withServer(buildApp(role, service), async (baseUrl) => {
      const response = await fetch(
        `${baseUrl}/api/v1/inventory/movements/${MOVEMENT_ID}/reverse`,
        {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({
            reason: 'Incorrect entry',
            idempotencyKey: IDEMPOTENCY_KEY,
          }),
        },
      );
      assert.equal(response.status, 403);
    });
  }
});

test('invalid payloads and ids are rejected before the service', async () => {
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

    const badReceipt = await fetch(
      `${baseUrl}/api/v1/ingredients/${INGREDIENT_ID}/receipts`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ quantity: 5 }),
      },
    );
    assert.equal(badReceipt.status, 400);

    const badWastage = await fetch(
      `${baseUrl}/api/v1/inventory/ingredients/${INGREDIENT_ID}/adjustments`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'set',
          movementType: 'wastage',
          quantity: 2,
          reason: 'Waste',
          idempotencyKey: IDEMPOTENCY_KEY,
        }),
      },
    );
    assert.equal(badWastage.status, 400);
  });
});

test('every role without a route is denied consistently', async () => {
  for (const role of USER_ROLES) {
    await withServer(buildApp(role, new FakeInventoryService()), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/ingredients`);
      if (role === 'admin' || role === 'baker') {
        assert.equal(response.status, 200);
      } else {
        assert.equal(response.status, 403);
      }
    });
  }
});

import assert from 'node:assert/strict';
import test from 'node:test';
import {
  createIngredientSchema,
  createInventoryCategorySchema,
  ingredientAdjustmentSchema,
  ingredientPurchaseSchema,
  listAllMovementsQuerySchema,
  listIngredientsQuerySchema,
  lowStockQuerySchema,
  recordInventoryAdjustmentSchema,
  recordReceiptSchema,
  reverseMovementSchema,
  updateIngredientSchema,
  updateInventoryCategorySchema,
} from '../src/modules/inventory/inventory.schemas';

const INGREDIENT_ID = '55555555-5555-4555-8555-555555555555';

test('ingredient schema accepts bakery stock attributes', () => {
  const result = createIngredientSchema.safeParse({
    name: 'Bread Flour',
    departmentScope: 'bakery',
    unitOfMeasure: 'kg',
    lowStockThreshold: 5.5,
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.lowStockThreshold, 5.5);
    assert.equal(result.data.isActive, true);
  }
});

test('ingredient schema rejects bad scope, blank unit, and >3 decimals', () => {
  assert.equal(
    createIngredientSchema.safeParse({
      name: 'Flour',
      departmentScope: 'kitchen',
      unitOfMeasure: 'kg',
    }).success,
    false,
  );
  assert.equal(
    createIngredientSchema.safeParse({
      name: 'Flour',
      departmentScope: 'bakery',
      unitOfMeasure: '   ',
    }).success,
    false,
  );
  assert.equal(
    createIngredientSchema.safeParse({
      name: 'Flour',
      departmentScope: 'bakery',
      unitOfMeasure: 'kg',
      lowStockThreshold: 1.2345,
    }).success,
    false,
  );
});

test('ingredient update requires at least one field', () => {
  assert.equal(updateIngredientSchema.safeParse({}).success, false);
  assert.equal(updateIngredientSchema.safeParse({ unitOfMeasure: 'g' }).success, true);
});

test('ingredient list filters coerce booleans and reject unknown fields', () => {
  const result = listIngredientsQuerySchema.safeParse({
    scope: 'shared',
    isActive: 'true',
    lowStock: 'false',
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.isActive, true);
    assert.equal(result.data.lowStock, false);
  }

  assert.equal(listIngredientsQuerySchema.safeParse({ scope: 'all' }).success, false);
  assert.equal(listIngredientsQuerySchema.safeParse({ unknown: 'x' }).success, false);
});

test('purchase and adjustment schemas enforce quantities and reasons', () => {
  assert.equal(
    ingredientPurchaseSchema.safeParse({ quantity: 10 }).success,
    true,
  );
  assert.equal(
    ingredientPurchaseSchema.safeParse({ quantity: 0 }).success,
    false,
  );
  assert.equal(
    ingredientAdjustmentSchema.safeParse({
      newQuantity: 0,
      reason: 'Physical count',
    }).success,
    true,
  );
  assert.equal(
    ingredientAdjustmentSchema.safeParse({ newQuantity: 1 }).success,
    false,
  );
  assert.equal(
    ingredientAdjustmentSchema.safeParse({
      newQuantity: 1,
      reason: '   ',
    }).success,
    false,
  );
  assert.equal(
    ingredientAdjustmentSchema.safeParse({
      newQuantity: 1,
      reason: 'ok',
      ingredientId: INGREDIENT_ID,
    }).success,
    false,
  );
});

test('ingredient schema accepts category assignment and category filter', () => {
  const result = createIngredientSchema.safeParse({
    name: 'Flour',
    departmentScope: 'bakery',
    unitOfMeasure: 'kg',
    categoryId: INGREDIENT_ID,
  });
  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.categoryId, INGREDIENT_ID);
  }

  const list = listIngredientsQuerySchema.safeParse({
    categoryId: INGREDIENT_ID,
    lowStock: 'true',
  });
  assert.equal(list.success, true);
  assert.equal(listIngredientsQuerySchema.safeParse({ categoryId: 'bad' }).success, false);
});

test('inventory category schemas validate scope and updates', () => {
  const created = createInventoryCategorySchema.safeParse({
    name: 'Dry Goods',
    departmentScope: 'bakery',
    description: 'Flour, sugar',
    sortOrder: 2,
  });
  assert.equal(created.success, true);
  if (created.success) {
    assert.equal(created.data.isActive, true);
    assert.equal(created.data.sortOrder, 2);
  }

  assert.equal(
    createInventoryCategorySchema.safeParse({
      name: 'Bad',
      departmentScope: 'kitchen',
    }).success,
    false,
  );
  assert.equal(updateInventoryCategorySchema.safeParse({}).success, false);
  assert.equal(
    updateInventoryCategorySchema.safeParse({ description: null }).success,
    true,
  );
});

test('receipt schema requires idempotency and valid cost/unit', () => {
  const valid = recordReceiptSchema.safeParse({
    quantity: 2.5,
    unit: 'kilograms',
    supplierName: 'Supplier',
    totalCostEtb: 250.5,
    idempotencyKey: 'receipt-key-0001',
  });
  assert.equal(valid.success, true);
  if (valid.success) {
    assert.equal(valid.data.unit, 'kg');
    assert.equal(valid.data.isPartialDelivery, false);
  }

  assert.equal(recordReceiptSchema.safeParse({ quantity: 1 }).success, false);
  assert.equal(
    recordReceiptSchema.safeParse({
      quantity: 1,
      idempotencyKey: 'short',
    }).success,
    false,
  );
  assert.equal(
    recordReceiptSchema.safeParse({
      quantity: 1,
      totalCostEtb: 1.234,
      idempotencyKey: 'receipt-key-0001',
    }).success,
    false,
  );
});

test('unified adjustment schema handles adjustment and wastage rules', () => {
  const adjustment = recordInventoryAdjustmentSchema.safeParse({
    mode: 'delta',
    movementType: 'adjustment',
    quantity: -1.25,
    reason: 'Stock count variance',
    idempotencyKey: 'adjust-key-0001',
  });
  assert.equal(adjustment.success, true);

  assert.equal(
    recordInventoryAdjustmentSchema.safeParse({
      mode: 'delta',
      movementType: 'wastage',
      quantity: 2,
      reason: 'Spilled',
      idempotencyKey: 'waste-key-0001',
    }).success,
    true,
  );
  assert.equal(
    recordInventoryAdjustmentSchema.safeParse({
      mode: 'set',
      movementType: 'wastage',
      quantity: 2,
      reason: 'Spilled',
      idempotencyKey: 'waste-key-0001',
    }).success,
    false,
  );
  assert.equal(
    recordInventoryAdjustmentSchema.safeParse({
      mode: 'set',
      movementType: 'adjustment',
      quantity: -1,
      reason: 'Count',
      idempotencyKey: 'adjust-key-0001',
    }).success,
    false,
  );
  assert.equal(
    recordInventoryAdjustmentSchema.safeParse({
      mode: 'delta',
      movementType: 'adjustment',
      quantity: 0,
      reason: 'Count',
      idempotencyKey: 'adjust-key-0001',
    }).success,
    false,
  );
});

test('movement, reversal, and low-stock query schemas enforce filters', () => {
  const movements = listAllMovementsQuerySchema.safeParse({
    itemType: 'ingredient',
    movementType: 'purchase_in',
    limit: '25',
  });
  assert.equal(movements.success, true);
  if (movements.success) {
    assert.equal(movements.data.limit, 25);
  }
  assert.equal(
    listAllMovementsQuerySchema.safeParse({ movementType: 'invalid' }).success,
    false,
  );

  assert.equal(
    reverseMovementSchema.safeParse({
      reason: 'Wrong item',
      idempotencyKey: 'reverse-key-0001',
    }).success,
    true,
  );
  assert.equal(
    reverseMovementSchema.safeParse({
      reason: '',
      idempotencyKey: 'reverse-key-0001',
    }).success,
    false,
  );

  const lowStock = lowStockQuerySchema.safeParse({
    status: 'active',
    itemType: 'product',
  });
  assert.equal(lowStock.success, true);
  if (lowStock.success) {
    assert.equal(lowStock.data.limit, 100);
  }
  assert.equal(lowStockQuerySchema.safeParse({ status: 'closed' }).success, false);
});

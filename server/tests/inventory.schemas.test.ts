import assert from 'node:assert/strict';
import test from 'node:test';
import {
  createIngredientSchema,
  ingredientAdjustmentSchema,
  ingredientPurchaseSchema,
  listIngredientsQuerySchema,
  updateIngredientSchema,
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

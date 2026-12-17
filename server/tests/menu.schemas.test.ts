import assert from 'node:assert/strict';
import test from 'node:test';
import {
  categoryStatusSchema,
  createCategorySchema,
  listCategoriesQuerySchema,
  updateCategorySchema,
} from '../src/modules/menu/categories.schemas';
import {
  createProductSchema,
  listProductsQuerySchema,
  productAvailabilitySchema,
  productStatusSchema,
  updateProductSchema,
} from '../src/modules/menu/products.schemas';

const CATEGORY_ID = '33333333-3333-4333-8333-333333333333';

test('category schema accepts a valid bakery category', () => {
  const result = createCategorySchema.safeParse({
    name: 'Cakes & Pastries',
    department: 'bakery',
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.sortOrder, 0);
    assert.equal(result.data.isActive, true);
  }
});

test('category schema rejects unknown departments and empty names', () => {
  assert.equal(
    createCategorySchema.safeParse({ name: 'Invalid', department: 'kitchen' }).success,
    false,
  );
  assert.equal(
    createCategorySchema.safeParse({ name: '   ', department: 'bakery' }).success,
    false,
  );
});

test('category update requires at least one field', () => {
  assert.equal(updateCategorySchema.safeParse({}).success, false);
  assert.equal(updateCategorySchema.safeParse({ sortOrder: 2 }).success, true);
});

test('category status and list filters are strict', () => {
  assert.equal(categoryStatusSchema.safeParse({ isActive: false }).success, true);
  assert.equal(categoryStatusSchema.safeParse({ isActive: 'false' }).success, false);
  assert.equal(
    listCategoriesQuerySchema.safeParse({ department: 'drinks', isActive: 'true' })
      .success,
    true,
  );
  assert.equal(listCategoriesQuerySchema.safeParse({ isActive: 'yes' }).success, false);
  assert.equal(listCategoriesQuerySchema.safeParse({ extra: 'field' }).success, false);
});

test('product schema applies safe defaults', () => {
  const result = createProductSchema.safeParse({
    name: 'Fresh Bread',
    categoryId: CATEGORY_ID,
    unitPrice: 35.5,
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.unitOfMeasure, 'unit');
    assert.equal(result.data.trackFinishedStock, false);
    assert.equal(result.data.lowStockThreshold, 0);
    assert.equal(result.data.isActive, true);
    assert.equal(result.data.isAvailable, true);
  }
});

test('product schema rejects invalid prices and unknown fields', () => {
  const base = {
    name: 'Fresh Bread',
    categoryId: CATEGORY_ID,
    unitPrice: 35.5,
  };

  assert.equal(
    createProductSchema.safeParse({ ...base, unitPrice: 35.555 }).success,
    false,
  );
  assert.equal(
    createProductSchema.safeParse({ ...base, unitPrice: '35.50' }).success,
    false,
  );
  assert.equal(
    createProductSchema.safeParse({ ...base, department: 'bakery' }).success,
    false,
  );
});

test('product schema normalizes blank SKU values to null', () => {
  const result = createProductSchema.safeParse({
    name: 'Fresh Bread',
    categoryId: CATEGORY_ID,
    unitPrice: 35.5,
    sku: '   ',
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.sku, null);
  }
});

test('product update requires at least one field', () => {
  assert.equal(updateProductSchema.safeParse({}).success, false);
  assert.equal(updateProductSchema.safeParse({ unitPrice: 40 }).success, true);
});

test('product status and availability schemas require booleans', () => {
  assert.equal(productStatusSchema.safeParse({ isActive: true }).success, true);
  assert.equal(productStatusSchema.safeParse({ isActive: 1 }).success, false);
  assert.equal(
    productAvailabilitySchema.safeParse({ isAvailable: false }).success,
    true,
  );
  assert.equal(
    productAvailabilitySchema.safeParse({ isAvailable: 'false' }).success,
    false,
  );
});

test('product list query coerces pagination and validates limits', () => {
  const result = listProductsQuerySchema.safeParse({
    page: '2',
    pageSize: '50',
    isAvailable: 'true',
  });

  assert.equal(result.success, true);
  if (result.success) {
    assert.equal(result.data.page, 2);
    assert.equal(result.data.pageSize, 50);
    assert.equal(result.data.isAvailable, true);
    assert.equal(result.data.sortBy, 'name');
  }

  assert.equal(listProductsQuerySchema.safeParse({ pageSize: '101' }).success, false);
  assert.equal(listProductsQuerySchema.safeParse({ sortBy: 'price' }).success, true);
  assert.equal(
    listProductsQuerySchema.safeParse({ sortBy: 'unknown' }).success,
    false,
  );
});

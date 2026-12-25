import assert from 'node:assert/strict';
import test from 'node:test';
import {
  areUnitsCompatible,
  compatibleUnitsFor,
  convertInventoryQuantity,
  normalizeInventoryUnit,
  roundInventoryQuantity,
} from '../src/modules/inventory/unitConversion';
import {
  firstRow,
  mapIngredientRow,
  mapLowStockAlertRow,
  mapStockMovementRow,
  mapStockReceiptRow,
} from '../src/modules/inventory/inventory.types';

test('inventory unit normalization and conversion support standard units', () => {
  assert.equal(normalizeInventoryUnit(' kilograms '), 'kg');
  assert.equal(normalizeInventoryUnit('Litres'), 'L');
  assert.equal(normalizeInventoryUnit('pc'), 'piece');
  assert.equal(normalizeInventoryUnit('custom'), 'custom');

  assert.equal(convertInventoryQuantity(2.5, 'kg', 'g'), 2500);
  assert.equal(convertInventoryQuantity(500, 'g', 'kg'), 0.5);
  assert.equal(convertInventoryQuantity(1.25, 'L', 'ml'), 1250);
  assert.equal(convertInventoryQuantity(250, 'ml', 'L'), 0.25);
  assert.equal(convertInventoryQuantity(3, 'piece', 'pieces'), 3);

  assert.equal(areUnitsCompatible('kg', 'g'), true);
  assert.equal(areUnitsCompatible('L', 'ml'), true);
  assert.equal(areUnitsCompatible('kg', 'L'), false);
  assert.deepEqual(compatibleUnitsFor('kg'), ['kg', 'g']);
  assert.deepEqual(compatibleUnitsFor('piece'), ['piece']);
  assert.equal(roundInventoryQuantity(1.23456), 1.235);

  assert.throws(() => convertInventoryQuantity(1, 'kg', 'L'));
  assert.throws(() => convertInventoryQuantity(-1, 'kg', 'g'));
  assert.throws(() => normalizeInventoryUnit('   '));
});

test('ingredient mapper includes category, valuation, and low-stock state', () => {
  const dto = mapIngredientRow({
    id: '55555555-5555-4555-8555-555555555555',
    name: 'Flour',
    department_scope: 'bakery',
    category_id: '77777777-7777-4777-8777-777777777777',
    unit_of_measure: 'kg',
    low_stock_threshold: '5.000',
    latest_unit_cost_etb: '90.00',
    average_unit_cost_etb: '88.5000',
    is_active: true,
    created_by: '99999999-9999-4999-8999-999999999999',
    created_at: '2026-01-01T00:00:00.000Z',
    updated_at: '2026-01-01T00:00:00.000Z',
    category: { id: '77777777-7777-4777-8777-777777777777', name: 'Dry Goods' },
    ingredient_stock: { quantity_on_hand: '4.500', updated_at: '2026-01-01T00:00:00.000Z' },
  });

  assert.equal(dto.categoryName, 'Dry Goods');
  assert.equal(dto.quantityOnHand, 4.5);
  assert.equal(dto.isLowStock, true);
  assert.equal(dto.averageUnitCostEtb, 88.5);
  assert.equal(dto.stockValueEtb, 398.25);
});

test('movement mapper exposes balance, conversion, cost, and reversal metadata', () => {
  const dto = mapStockMovementRow({
    id: '88888888-8888-4888-8888-888888888888',
    product_id: null,
    ingredient_id: '55555555-5555-4555-8555-555555555555',
    movement_type: 'purchase_in',
    quantity_delta: '5.000',
    previous_balance: '15.000',
    balance_after: '20.000',
    unit_of_measure: 'kg',
    input_quantity: '5000.000',
    input_unit: 'g',
    unit_cost_etb: '90.0000',
    total_cost_etb: '450.00',
    reference_type: 'stock_receipt',
    reference_id: 'receipt-id',
    related_movement_id: null,
    reason: null,
    recorded_by: '99999999-9999-4999-8999-999999999999',
    created_at: '2026-01-01T00:00:00.000Z',
    recorded_by_user: { full_name: 'Admin User' },
    ingredient: { name: 'Flour', unit_of_measure: 'kg' },
    product: null,
  });

  assert.equal(dto.itemType, 'ingredient');
  assert.equal(dto.previousBalance, 15);
  assert.equal(dto.inputQuantity, 5000);
  assert.equal(dto.inputUnit, 'g');
  assert.equal(dto.unitCostEtb, 90);
  assert.equal(dto.recordedByName, 'Admin User');
  assert.equal(dto.isReversible, true);
});

test('receipt and low-stock mappers handle joined item data', () => {
  const receipt = mapStockReceiptRow({
    id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    ingredient_id: '55555555-5555-4555-8555-555555555555',
    quantity_received: '2.500',
    unit_of_measure: 'kg',
    base_quantity: '2.500',
    ingredient_unit: 'kg',
    supplier_name: 'Supplier',
    total_cost_etb: '225.50',
    unit_cost_etb: '90.2000',
    received_at: '2026-01-01T00:00:00.000Z',
    delivery_reference: 'DN-1',
    is_partial_delivery: true,
    notes: 'Partial',
    received_by: '99999999-9999-4999-8999-999999999999',
    created_at: '2026-01-01T00:00:00.000Z',
    ingredient: { name: 'Flour', unit_of_measure: 'kg' },
    received_by_user: { full_name: 'Admin User' },
  });

  assert.equal(receipt.ingredientName, 'Flour');
  assert.equal(receipt.quantityReceived, 2.5);
  assert.equal(receipt.unitCostEtb, 90.2);
  assert.equal(receipt.isPartialDelivery, true);

  const alert = mapLowStockAlertRow({
    id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    item_type: 'product',
    ingredient_id: null,
    product_id: '66666666-6666-4666-8666-666666666666',
    status: 'active',
    current_quantity: '1.000',
    threshold_quantity: '2.000',
    triggered_at: '2026-01-01T00:00:00.000Z',
    resolved_at: null,
    updated_at: '2026-01-01T00:00:00.000Z',
    ingredient: null,
    product: { name: 'Fresh Bread', unit_of_measure: 'piece' },
  });

  assert.equal(alert.itemType, 'product');
  assert.equal(alert.itemName, 'Fresh Bread');
  assert.equal(alert.currentQuantity, 1);
  assert.equal(alert.thresholdQuantity, 2);
});

test('firstRow normalizes Supabase relation shapes', () => {
  assert.equal(firstRow(null), null);
  assert.equal(firstRow(undefined), null);
  assert.deepEqual(firstRow({ id: '1' }), { id: '1' });
  assert.deepEqual(firstRow([{ id: '1' }]), { id: '1' });
  assert.equal(firstRow([]), null);
});

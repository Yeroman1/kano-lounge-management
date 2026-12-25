import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/core/network/idempotency_key.dart';
import 'package:kano_lounge_client/features/inventory/domain/inventory_models.dart';

void main() {
  test('parses Phase 10 ingredient, category, and cost fields', () {
    final ingredient = Ingredient.fromJson({
      'id': 'ingredient-1',
      'name': 'Bread Flour',
      'departmentScope': 'bakery',
      'categoryId': 'category-1',
      'categoryName': 'Flour',
      'unitOfMeasure': 'kg',
      'lowStockThreshold': 5,
      'isActive': true,
      'quantityOnHand': 20,
      'isLowStock': false,
      'latestUnitCostEtb': 44,
      'averageUnitCostEtb': 45,
      'stockValueEtb': 900,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-02T00:00:00.000Z',
    });
    expect(ingredient.categoryName, 'Flour');
    expect(ingredient.costLabel, 'ETB 45 / kg');
    expect(ingredient.valueLabel, 'ETB 900');

    final category = InventoryCategory.fromJson({
      'id': 'category-1',
      'name': 'Flour',
      'departmentScope': 'bakery',
      'description': 'Baking flours',
      'sortOrder': 1,
      'isActive': true,
      'itemCount': 2,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    });
    expect(category.itemCount, 2);
    expect(category.departmentScope, IngredientScope.bakery);
  });

  test('serializes receipt and adjustment inputs with idempotency keys', () {
    final receipt = StockReceiptInput(
      quantity: 500,
      unit: 'g',
      supplierName: ' Kano Millers ',
      totalCostEtb: 400,
      idempotencyKey: 'receipt-12345678',
    ).toJson();
    expect(receipt['quantity'], 500);
    expect(receipt['unit'], 'g');
    expect(receipt['supplierName'], 'Kano Millers');
    expect(receipt['isPartialDelivery'], false);
    expect(receipt['idempotencyKey'], 'receipt-12345678');

    final wastage = StockAdjustmentInput(
      mode: AdjustmentMode.delta,
      type: AdjustmentType.wastage,
      quantity: 2,
      reason: ' Damaged ',
      idempotencyKey: 'wastage-12345678',
    ).toJson();
    expect(wastage['mode'], 'delta');
    expect(wastage['movementType'], 'wastage');
    expect(wastage['reason'], 'Damaged');
  });

  test('parses movement ledger and inventory summary shapes', () {
    final movement = StockMovement.fromJson({
      'id': 'movement-1',
      'itemType': 'ingredient',
      'itemId': 'ingredient-1',
      'itemName': 'Bread Flour',
      'unitOfMeasure': 'kg',
      'movementType': 'wastage',
      'quantityDelta': -2,
      'previousBalance': 20,
      'balanceAfter': 18,
      'inputQuantity': 2000,
      'inputUnit': 'g',
      'totalCostEtb': 90,
      'isReversible': true,
      'createdAt': '2026-01-02T00:00:00.000Z',
    });
    expect(movement.typeLabel, 'Wastage');
    expect(movement.effectivePreviousBalance, 20);
    expect(movement.isReversible, true);
    expect(movement.totalCostLabel, 'ETB 90');

    final summary = InventorySummary.fromJson({
      'totalIngredients': 4,
      'activeIngredients': 3,
      'totalFinishedProducts': 2,
      'lowStockIngredients': 1,
      'lowStockProducts': 1,
      'activeAlerts': 2,
      'totalCategories': 3,
      'totalValuationEtb': 1250.5,
      'recentMovements': [
        {
          'id': 'movement-1',
          'itemType': 'ingredient',
          'itemId': 'ingredient-1',
          'itemName': 'Bread Flour',
          'movementType': 'purchase_in',
          'quantityDelta': 10,
          'balanceAfter': 20,
        },
      ],
    });
    expect(summary.activeAlerts, 2);
    expect(summary.valuationLabel, 'ETB 1250.5');
    expect(summary.recentMovements, hasLength(1));
  });

  test('parses receipt, reversal, valuation, and low-stock results', () {
    final receiptResult = ReceiptOperationResult.fromJson({
      'receipt': {
        'id': 'receipt-1',
        'ingredientId': 'ingredient-1',
        'ingredientName': 'Bread Flour',
        'quantityReceived': 500,
        'unitOfMeasure': 'g',
        'baseQuantity': 0.5,
        'ingredientUnit': 'kg',
        'supplierName': 'Kano Millers',
        'totalCostEtb': 400,
        'unitCostEtb': 0.8,
        'receivedAt': '2026-01-02T00:00:00.000Z',
        'isPartialDelivery': false,
      },
      'ingredient': {
        'id': 'ingredient-1',
        'name': 'Bread Flour',
        'departmentScope': 'bakery',
        'unitOfMeasure': 'kg',
        'quantityOnHand': 20.5,
        'isLowStock': false,
        'isActive': true,
      },
      'replayed': true,
    });
    expect(receiptResult.replayed, true);
    expect(receiptResult.receipt.quantityLabel, '500 g');
    expect(receiptResult.ingredient.quantityOnHand, 20.5);

    final reversal = ReversalOperationResult.fromJson({
      'movementId': 'reversal-1',
      'reversedMovementId': 'movement-1',
      'targetType': 'ingredient',
      'targetId': 'ingredient-1',
      'quantityOnHand': 18,
      'replayed': false,
    });
    expect(reversal.reversedMovementId, 'movement-1');
    expect(reversal.quantityOnHand, 18);

    final valuation = StockValuation.fromJson({
      'totalItems': 1,
      'itemsWithCost': 1,
      'itemsMissingCost': 0,
      'totalValueEtb': 900,
      'items': [
        {
          'itemType': 'ingredient',
          'itemId': 'ingredient-1',
          'name': 'Bread Flour',
          'unitOfMeasure': 'kg',
          'quantityOnHand': 20,
          'unitCostEtb': 45,
          'valueEtb': 900,
          'costSource': 'average',
        },
      ],
    });
    expect(valuation.totalValueLabel, 'ETB 900');
    expect(valuation.items.single.costSourceLabel, 'Weighted average');

    final alert = LowStockAlert.fromJson({
      'id': 'alert-1',
      'itemType': 'ingredient',
      'itemId': 'ingredient-1',
      'itemName': 'Bread Flour',
      'unitOfMeasure': 'kg',
      'status': 'active',
      'currentQuantity': 2,
      'thresholdQuantity': 5,
    });
    expect(alert.quantityLabel, '2 / 5 kg');
  });

  test('query params include Phase 10 filters and idempotency keys are unique', () {
    expect(
      const IngredientQuery(
        categoryId: 'category-1',
        lowStock: true,
      ).toQueryParameters(),
      {'lowStock': 'true', 'categoryId': 'category-1'},
    );
    expect(
      const InventoryMovementQuery(
        itemType: 'product',
        movementType: 'wastage',
        limit: 10,
      ).toQueryParameters(),
      {'limit': '10', 'itemType': 'product', 'movementType': 'wastage'},
    );
    expect(
      const LowStockQuery(itemType: 'ingredient').toQueryParameters(),
      {'status': 'active', 'limit': '100', 'itemType': 'ingredient'},
    );

    final first = newIdempotencyKey('receipt');
    final second = newIdempotencyKey('receipt');
    expect(first.length, greaterThanOrEqualTo(8));
    expect(first, isNot(second));
  });
}

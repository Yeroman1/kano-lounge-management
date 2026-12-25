import 'package:kano_lounge_client/features/inventory/domain/inventory_models.dart';
import 'package:kano_lounge_client/features/inventory/domain/inventory_repository.dart';
import 'package:kano_lounge_client/features/production/domain/production_models.dart';
import 'package:kano_lounge_client/features/production/domain/production_repository.dart';
import 'package:kano_lounge_client/features/recipes/domain/recipe_models.dart';
import 'package:kano_lounge_client/features/recipes/domain/recipe_repository.dart';

Ingredient testIngredient({
  String id = 'ingredient-1',
  String name = 'Bread Flour',
  IngredientScope scope = IngredientScope.bakery,
  double quantityOnHand = 20,
  double lowStockThreshold = 5,
  bool isActive = true,
  String? categoryId,
  String? categoryName,
  String unitOfMeasure = 'kg',
  double? latestUnitCostEtb,
  double? averageUnitCostEtb,
  double? stockValueEtb,
}) {
  return Ingredient(
    id: id,
    name: name,
    departmentScope: scope,
    unitOfMeasure: unitOfMeasure,
    lowStockThreshold: lowStockThreshold,
    isActive: isActive,
    quantityOnHand: quantityOnHand,
    isLowStock:
        lowStockThreshold > 0 && quantityOnHand <= lowStockThreshold,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    categoryId: categoryId,
    categoryName: categoryName,
    latestUnitCostEtb: latestUnitCostEtb,
    averageUnitCostEtb: averageUnitCostEtb,
    stockValueEtb: stockValueEtb,
  );
}

InventoryCategory testCategory({
  String id = 'category-1',
  String name = 'Flour',
  IngredientScope scope = IngredientScope.bakery,
  String? description,
  int sortOrder = 0,
  bool isActive = true,
  int itemCount = 0,
}) {
  return InventoryCategory(
    id: id,
    name: name,
    departmentScope: scope,
    description: description,
    sortOrder: sortOrder,
    isActive: isActive,
    itemCount: itemCount,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

StockReceipt testReceipt({
  String id = 'receipt-1',
  String ingredientId = 'ingredient-1',
  String ingredientName = 'Bread Flour',
  double quantityReceived = 10,
  String unitOfMeasure = 'kg',
  String? supplierName,
  double? totalCostEtb,
}) {
  return StockReceipt(
    id: id,
    ingredientId: ingredientId,
    ingredientName: ingredientName,
    quantityReceived: quantityReceived,
    unitOfMeasure: unitOfMeasure,
    baseQuantity: quantityReceived,
    ingredientUnit: 'kg',
    supplierName: supplierName,
    totalCostEtb: totalCostEtb,
    unitCostEtb: totalCostEtb == null ? null : totalCostEtb / quantityReceived,
    receivedAt: DateTime(2026, 1, 2),
    deliveryReference: null,
    isPartialDelivery: false,
    notes: null,
    receivedByName: 'Admin One',
    createdAt: DateTime(2026, 1, 2),
  );
}

LowStockAlert testLowStockAlert({
  String id = 'alert-1',
  String itemType = 'ingredient',
  String itemId = 'ingredient-1',
  String itemName = 'Bread Flour',
  String? unitOfMeasure = 'kg',
  String status = 'active',
  double currentQuantity = 2,
  double thresholdQuantity = 5,
}) {
  return LowStockAlert(
    id: id,
    itemType: itemType,
    itemId: itemId,
    itemName: itemName,
    unitOfMeasure: unitOfMeasure,
    status: status,
    currentQuantity: currentQuantity,
    thresholdQuantity: thresholdQuantity,
    triggeredAt: DateTime(2026, 1, 2),
    resolvedAt: null,
    updatedAt: DateTime(2026, 1, 2),
  );
}

ProductStock testProductStock({
  String productId = 'product-1',
  String name = 'Fresh Bread',
  double quantityOnHand = 12,
  bool isLowStock = false,
}) {
  return ProductStock(
    productId: productId,
    name: name,
    categoryName: 'Bread',
    unitOfMeasure: 'unit',
    quantityOnHand: quantityOnHand,
    lowStockThreshold: 5,
    isLowStock: isLowStock,
    isActive: true,
    updatedAt: DateTime(2026, 1, 1),
  );
}

StockMovement testMovement({
  String id = 'movement-1',
  String movementType = 'purchase_in',
  double quantityDelta = 10,
  double balanceAfter = 20,
  String? reason,
  String itemType = 'ingredient',
  String itemId = 'ingredient-1',
  bool isReversible = true,
}) {
  return StockMovement(
    id: id,
    itemType: itemType,
    itemId: itemId,
    itemName: 'Bread Flour',
    unitOfMeasure: 'kg',
    movementType: movementType,
    quantityDelta: quantityDelta,
    balanceAfter: balanceAfter,
    referenceType: 'manual_purchase',
    referenceId: null,
    reason: reason,
    recordedByName: 'Admin One',
    createdAt: DateTime(2026, 1, 1),
    isReversible: isReversible,
  );
}

class FakeInventoryRepository implements InventoryRepository {
  FakeInventoryRepository({
    List<Ingredient>? ingredients,
    List<ProductStock>? productStock,
    List<StockMovement>? movements,
    List<InventoryCategory>? categories,
    List<StockReceipt>? receipts,
    List<LowStockAlert>? alerts,
    StockValuation? initialValuation,
    InventorySummary? initialSummary,
  }) : ingredients = [...?ingredients],
       productStock = [...?productStock],
       movements = [...?movements],
       categories = [...?categories],
       receipts = [...?receipts],
       alerts = [...?alerts],
       valuation = initialValuation,
       summary = initialSummary;

  final List<Ingredient> ingredients;
  final List<ProductStock> productStock;
  final List<StockMovement> movements;
  final List<InventoryCategory> categories;
  final List<StockReceipt> receipts;
  final List<LowStockAlert> alerts;
  StockValuation? valuation;
  InventorySummary? summary;

  IngredientInput? lastCreate;
  IngredientInput? lastUpdate;
  double? lastPurchaseQuantity;
  double? lastAdjustmentQuantity;
  String? lastAdjustReason;
  String? lastStatusId;
  bool? lastStatusValue;
  InventoryCategoryInput? lastCategoryCreate;
  InventoryCategoryInput? lastCategoryUpdate;
  StockReceiptInput? lastReceiptInput;
  String? lastReceiptIngredientId;
  StockAdjustmentInput? lastAdjustmentInput;
  String? lastAdjustedIngredientId;
  String? lastAdjustedProductId;
  String? lastReversedMovementId;
  String? lastReversalReason;
  String? lastReversalKey;
  InventoryMovementQuery? lastMovementQuery;
  StockReceiptsQuery? lastReceiptsQuery;
  LowStockQuery? lastLowStockQuery;

  @override
  bool get isConfigured => true;

  @override
  Future<List<Ingredient>> listIngredients(IngredientQuery query) async {
    return ingredients
        .where(
          (ingredient) =>
              (query.scope == null ||
                  ingredient.departmentScope == query.scope) &&
              (query.isActive == null ||
                  ingredient.isActive == query.isActive) &&
              (query.categoryId == null ||
                  ingredient.categoryId == query.categoryId) &&
              (!query.lowStock || ingredient.isLowStock),
        )
        .toList(growable: false);
  }

  @override
  Future<Ingredient> getIngredient(String id) async {
    return ingredients.firstWhere((ingredient) => ingredient.id == id);
  }

  @override
  Future<Ingredient> createIngredient(IngredientInput input) async {
    lastCreate = input;
    final ingredient = testIngredient(
      id: 'ingredient-${ingredients.length + 1}',
      name: input.name,
      scope: input.departmentScope,
      quantityOnHand: 0,
      lowStockThreshold: input.lowStockThreshold,
      categoryId: input.categoryId,
      unitOfMeasure: input.unitOfMeasure,
    );
    ingredients.add(ingredient);
    return ingredient;
  }

  @override
  Future<Ingredient> updateIngredient(String id, IngredientInput input) async {
    lastUpdate = input;
    final index = ingredients.indexWhere((ingredient) => ingredient.id == id);
    final current = ingredients[index];
    final updated = testIngredient(
      id: id,
      name: input.name,
      scope: input.departmentScope,
      quantityOnHand: current.quantityOnHand,
      lowStockThreshold: input.lowStockThreshold,
      isActive: current.isActive,
      categoryId: input.includeCategoryId
          ? input.categoryId
          : current.categoryId,
      unitOfMeasure: input.unitOfMeasure,
    );
    ingredients[index] = updated;
    return updated;
  }

  @override
  Future<Ingredient> setIngredientStatus(String id, bool isActive) async {
    lastStatusId = id;
    lastStatusValue = isActive;
    final index = ingredients.indexWhere((ingredient) => ingredient.id == id);
    final current = ingredients[index];
    final updated = testIngredient(
      id: id,
      name: current.name,
      scope: current.departmentScope,
      quantityOnHand: current.quantityOnHand,
      lowStockThreshold: current.lowStockThreshold,
      isActive: isActive,
    );
    ingredients[index] = updated;
    return updated;
  }

  @override
  Future<Ingredient> recordPurchase(
    String id,
    double quantity, {
    String? reason,
  }) async {
    lastPurchaseQuantity = quantity;
    final index = ingredients.indexWhere((ingredient) => ingredient.id == id);
    final current = ingredients[index];
    final updated = testIngredient(
      id: id,
      name: current.name,
      scope: current.departmentScope,
      quantityOnHand: current.quantityOnHand + quantity,
      lowStockThreshold: current.lowStockThreshold,
      isActive: current.isActive,
    );
    ingredients[index] = updated;
    return updated;
  }

  @override
  Future<Ingredient> adjustStock(
    String id,
    double newQuantity,
    String reason,
  ) async {
    lastAdjustmentQuantity = newQuantity;
    lastAdjustReason = reason;
    final index = ingredients.indexWhere((ingredient) => ingredient.id == id);
    final current = ingredients[index];
    final updated = testIngredient(
      id: id,
      name: current.name,
      scope: current.departmentScope,
      quantityOnHand: newQuantity,
      lowStockThreshold: current.lowStockThreshold,
      isActive: current.isActive,
    );
    ingredients[index] = updated;
    return updated;
  }

  @override
  Future<List<StockMovement>> listIngredientMovements(
    String id, {
    int limit = 25,
  }) async {
    return List.unmodifiable(movements.take(limit));
  }

  @override
  Future<List<ProductStock>> listProductStock() async {
    return List.unmodifiable(productStock);
  }

  @override
  Future<ProductStock> adjustProductStock(
    String productId,
    double newQuantity,
    String reason,
  ) async {
    lastAdjustmentQuantity = newQuantity;
    lastAdjustReason = reason;
    final index = productStock.indexWhere(
      (stock) => stock.productId == productId,
    );
    final current = productStock[index];
    final updated = ProductStock(
      productId: current.productId,
      name: current.name,
      categoryName: current.categoryName,
      unitOfMeasure: current.unitOfMeasure,
      quantityOnHand: newQuantity,
      lowStockThreshold: current.lowStockThreshold,
      isLowStock: newQuantity <= current.lowStockThreshold,
      isActive: current.isActive,
      updatedAt: DateTime(2026, 1, 2),
    );
    productStock[index] = updated;
    return updated;
  }

  @override
  Future<List<InventoryCategory>> listCategories(
    InventoryCategoryQuery query,
  ) async {
    return categories
        .where(
          (category) =>
              (query.scope == null ||
                  category.departmentScope == query.scope) &&
              (query.isActive == null || category.isActive == query.isActive),
        )
        .toList(growable: false);
  }

  @override
  Future<InventoryCategory> createCategory(InventoryCategoryInput input) async {
    lastCategoryCreate = input;
    final category = InventoryCategory(
      id: 'category-${categories.length + 1}',
      name: input.name,
      departmentScope: input.departmentScope,
      description: input.description,
      sortOrder: input.sortOrder,
      isActive: input.isActive,
      itemCount: 0,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    categories.add(category);
    return category;
  }

  @override
  Future<InventoryCategory> updateCategory(
    String id,
    InventoryCategoryInput input,
  ) async {
    lastCategoryUpdate = input;
    final index = categories.indexWhere((category) => category.id == id);
    final current = categories[index];
    final updated = InventoryCategory(
      id: id,
      name: input.name,
      departmentScope: input.departmentScope,
      description: input.description,
      sortOrder: input.sortOrder,
      isActive: current.isActive,
      itemCount: current.itemCount,
      createdAt: current.createdAt,
      updatedAt: DateTime(2026, 1, 2),
    );
    categories[index] = updated;
    return updated;
  }

  @override
  Future<InventoryCategory> setCategoryStatus(String id, bool isActive) async {
    lastStatusId = id;
    lastStatusValue = isActive;
    final index = categories.indexWhere((category) => category.id == id);
    final current = categories[index];
    final updated = InventoryCategory(
      id: id,
      name: current.name,
      departmentScope: current.departmentScope,
      description: current.description,
      sortOrder: current.sortOrder,
      isActive: isActive,
      itemCount: current.itemCount,
      createdAt: current.createdAt,
      updatedAt: DateTime(2026, 1, 2),
    );
    categories[index] = updated;
    return updated;
  }

  @override
  Future<ReceiptOperationResult> recordReceipt(
    String ingredientId,
    StockReceiptInput input,
  ) async {
    lastReceiptIngredientId = ingredientId;
    lastReceiptInput = input;
    final index = ingredients.indexWhere((item) => item.id == ingredientId);
    final current = ingredients[index];
    final updated = testIngredient(
      id: current.id,
      name: current.name,
      scope: current.departmentScope,
      quantityOnHand: current.quantityOnHand + input.quantity,
      lowStockThreshold: current.lowStockThreshold,
      isActive: current.isActive,
      categoryId: current.categoryId,
      unitOfMeasure: current.unitOfMeasure,
    );
    ingredients[index] = updated;
    final receipt = testReceipt(
      id: 'receipt-${receipts.length + 1}',
      ingredientId: ingredientId,
      ingredientName: current.name,
      quantityReceived: input.quantity,
      unitOfMeasure: input.unit ?? current.unitOfMeasure,
      supplierName: input.supplierName,
      totalCostEtb: input.totalCostEtb,
    );
    receipts.insert(0, receipt);
    return ReceiptOperationResult(
      receipt: receipt,
      ingredient: updated,
      replayed: false,
    );
  }

  @override
  Future<List<StockReceipt>> listReceipts(StockReceiptsQuery query) async {
    lastReceiptsQuery = query;
    return receipts
        .where(
          (receipt) =>
              query.ingredientId == null ||
              receipt.ingredientId == query.ingredientId,
        )
        .take(query.limit)
        .toList(growable: false);
  }

  @override
  Future<StockOperationResult> adjustIngredientStock(
    String ingredientId,
    StockAdjustmentInput input,
  ) async {
    lastAdjustedIngredientId = ingredientId;
    lastAdjustmentInput = input;
    final index = ingredients.indexWhere((item) => item.id == ingredientId);
    final current = ingredients[index];
    final newQuantity = switch (input.mode) {
      AdjustmentMode.set => input.quantity,
      AdjustmentMode.delta =>
        input.type == AdjustmentType.wastage
            ? (current.quantityOnHand - input.quantity)
                  .clamp(0, double.infinity)
                  .toDouble()
            : current.quantityOnHand + input.quantity,
    };
    final updated = testIngredient(
      id: current.id,
      name: current.name,
      scope: current.departmentScope,
      quantityOnHand: newQuantity,
      lowStockThreshold: current.lowStockThreshold,
      isActive: current.isActive,
      categoryId: current.categoryId,
      unitOfMeasure: current.unitOfMeasure,
    );
    ingredients[index] = updated;
    return StockOperationResult(
      movementId: 'movement-${movements.length + 1}',
      targetType: 'ingredient',
      targetId: ingredientId,
      quantityOnHand: updated.quantityOnHand,
      changed: true,
      replayed: false,
    );
  }

  @override
  Future<StockOperationResult> adjustProductStockDetailed(
    String productId,
    StockAdjustmentInput input,
  ) async {
    lastAdjustedProductId = productId;
    lastAdjustmentInput = input;
    final index = productStock.indexWhere((stock) => stock.productId == productId);
    final current = productStock[index];
    final newQuantity = switch (input.mode) {
      AdjustmentMode.set => input.quantity,
      AdjustmentMode.delta =>
        input.type == AdjustmentType.wastage
            ? (current.quantityOnHand - input.quantity)
                  .clamp(0, double.infinity)
                  .toDouble()
            : current.quantityOnHand + input.quantity,
    };
    final updated = ProductStock(
      productId: current.productId,
      name: current.name,
      categoryName: current.categoryName,
      unitOfMeasure: current.unitOfMeasure,
      quantityOnHand: newQuantity,
      lowStockThreshold: current.lowStockThreshold,
      isLowStock:
          current.lowStockThreshold > 0 &&
          newQuantity <= current.lowStockThreshold,
      isActive: current.isActive,
      updatedAt: DateTime(2026, 1, 2),
    );
    productStock[index] = updated;
    return StockOperationResult(
      movementId: 'movement-${movements.length + 1}',
      targetType: 'product',
      targetId: productId,
      quantityOnHand: updated.quantityOnHand,
      changed: true,
      replayed: false,
    );
  }

  @override
  Future<List<StockMovement>> listMovements(
    InventoryMovementQuery query,
  ) async {
    lastMovementQuery = query;
    return movements
        .where(
          (movement) =>
              (query.itemType == null || movement.itemType == query.itemType) &&
              (query.itemId == null || movement.itemId == query.itemId) &&
              (query.movementType == null ||
                  movement.movementType == query.movementType),
        )
        .take(query.limit)
        .toList(growable: false);
  }

  @override
  Future<ReversalOperationResult> reverseMovement(
    String movementId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    lastReversedMovementId = movementId;
    lastReversalReason = reason;
    lastReversalKey = idempotencyKey;
    final movement = movements.firstWhere((item) => item.id == movementId);
    return ReversalOperationResult(
      movementId: 'reversal-${movements.length + 1}',
      reversedMovementId: movementId,
      targetType: movement.itemType,
      targetId: movement.itemId,
      quantityOnHand: movement.effectivePreviousBalance,
      replayed: false,
    );
  }

  @override
  Future<List<LowStockAlert>> listLowStock(LowStockQuery query) async {
    lastLowStockQuery = query;
    return alerts
        .where(
          (alert) =>
              alert.status == query.status &&
              (query.itemType == null || alert.itemType == query.itemType),
        )
        .take(query.limit)
        .toList(growable: false);
  }

  @override
  Future<StockValuation> getValuation() async {
    return valuation ??
        StockValuation(
          totalItems: ingredients.length,
          itemsWithCost: 0,
          itemsMissingCost: ingredients.length,
          totalValueEtb: 0,
          items: const [],
        );
  }

  @override
  Future<InventorySummary> getSummary() async {
    return summary ??
        InventorySummary(
          totalIngredients: ingredients.length,
          activeIngredients: ingredients.where((item) => item.isActive).length,
          totalFinishedProducts: productStock.length,
          lowStockIngredients: ingredients.where((item) => item.isLowStock).length,
          lowStockProducts: productStock.where((item) => item.isLowStock).length,
          activeAlerts: alerts.where((alert) => alert.status == 'active').length,
          totalCategories: categories.length,
          totalValuationEtb: 0,
          recentMovements: movements.take(5).toList(growable: false),
        );
  }
}

RecipeItem testRecipeItem({
  String ingredientId = 'ingredient-1',
  String ingredientName = 'Bread Flour',
  double quantity = 0.5,
}) {
  return RecipeItem(
    id: 'item-$ingredientId',
    ingredientId: ingredientId,
    ingredientName: ingredientName,
    unitOfMeasure: 'kg',
    quantity: quantity,
  );
}

RecipeVersion testRecipeVersion({
  String id = 'version-1',
  String recipeId = 'recipe-1',
  int versionNumber = 1,
  RecipeVersionStatus status = RecipeVersionStatus.active,
  List<RecipeItem>? items,
  String? notes,
}) {
  return RecipeVersion(
    id: id,
    recipeId: recipeId,
    versionNumber: versionNumber,
    status: status,
    notes: notes,
    createdByName: 'Admin One',
    createdAt: DateTime(2026, 1, 1),
    activatedAt: DateTime(2026, 1, 1),
    items: items ?? [testRecipeItem()],
  );
}

Recipe testRecipe({
  String id = 'recipe-1',
  String productId = 'product-1',
  String productName = 'Fresh Bread',
  RecipeVersion? activeVersion,
}) {
  return Recipe(
    id: id,
    productId: productId,
    productName: productName,
    name: '$productName Recipe',
    isActive: true,
    activeVersion: activeVersion ?? testRecipeVersion(),
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

class FakeRecipeRepository implements RecipeRepository {
  FakeRecipeRepository({Map<String, Recipe>? recipes, this.versions = const {}})
    : recipes = {...?recipes};

  final Map<String, Recipe> recipes;
  final Map<String, List<RecipeVersion>> versions;

  bool createRecipeCalled = false;
  List<RecipeItemInput>? lastItems;
  String? activatedVersionId;

  @override
  bool get isConfigured => true;

  @override
  Future<Recipe?> getByProduct(String productId) async {
    return recipes[productId];
  }

  @override
  Future<Recipe> createRecipe({required String productId, String? name}) async {
    createRecipeCalled = true;
    final recipe = Recipe(
      id: 'recipe-${recipes.length + 1}',
      productId: productId,
      productName: 'Fresh Bread',
      name: name ?? 'Fresh Bread Recipe',
      isActive: true,
      activeVersion: null,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    recipes[productId] = recipe;
    return recipe;
  }

  @override
  Future<List<RecipeVersion>> listVersions(String recipeId) async {
    return List.unmodifiable(versions[recipeId] ?? const <RecipeVersion>[]);
  }

  @override
  Future<RecipeVersion> getVersion(String versionId) async {
    for (final rows in versions.values) {
      for (final version in rows) {
        if (version.id == versionId) {
          return version;
        }
      }
    }
    return testRecipeVersion(id: versionId);
  }

  @override
  Future<RecipeVersion> createVersion({
    required String recipeId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async {
    lastItems = items;
    final version = testRecipeVersion(
      id: 'version-${items.length + 1}',
      recipeId: recipeId,
      status: RecipeVersionStatus.draft,
      items: [
        for (final item in items)
          testRecipeItem(
            ingredientId: item.ingredientId,
            quantity: item.quantity,
          ),
      ],
      notes: notes,
    );
    return version;
  }

  @override
  Future<RecipeVersion> updateVersion({
    required String versionId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async {
    lastItems = items;
    return testRecipeVersion(
      id: versionId,
      status: RecipeVersionStatus.draft,
      items: [
        for (final item in items)
          testRecipeItem(
            ingredientId: item.ingredientId,
            quantity: item.quantity,
          ),
      ],
      notes: notes,
    );
  }

  @override
  Future<RecipeVersion> activateVersion(String versionId) async {
    activatedVersionId = versionId;
    return testRecipeVersion(id: versionId);
  }
}

ProductionBatch testBatch({
  String id = 'batch-1',
  String batchCode = 'BATCH-000001',
  String productId = 'product-1',
  String productName = 'Fresh Bread',
  String bakerId = 'baker-1',
  ProductionBatchStatus status = ProductionBatchStatus.draft,
  double plannedQuantity = 10,
  double actualQuantity = 0,
  double wastageQuantity = 0,
  List<BatchConsumption>? consumptions,
}) {
  return ProductionBatch(
    id: id,
    batchCode: batchCode,
    productId: productId,
    productName: productName,
    productUnitOfMeasure: 'unit',
    bakerId: bakerId,
    bakerName: 'Baker One',
    plannedQuantity: plannedQuantity,
    actualQuantity: actualQuantity,
    wastageQuantity: wastageQuantity,
    status: status,
    notes: null,
    producedAt: DateTime(2026, 1, 1),
    startedAt: null,
    completedAt: null,
    completedByName: null,
    recipeVersionId: 'version-1',
    consumptions: consumptions ?? const <BatchConsumption>[],
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

class FakeProductionRepository implements ProductionRepository {
  FakeProductionRepository({List<ProductionBatch>? batches})
    : batches = [...?batches];

  final List<ProductionBatch> batches;

  bool createCalled = false;
  String? createdRecipeVersionId;
  String? startedId;
  String? completedId;
  String? cancelledId;
  String? updatedId;
  double? lastUpdatePlanned;
  double? lastActual;
  double? lastWastage;
  List<ConsumptionInput>? lastConsumptions;

  @override
  bool get isConfigured => true;

  @override
  Future<ProductionBatchPage> listBatches(ProductionQuery query) async {
    final filtered = batches
        .where((batch) => query.status == null || batch.status == query.status)
        .where(
          (batch) =>
              query.from == null ||
              (batch.producedAt != null &&
                  !batch.producedAt!.isBefore(query.from!)),
        )
        .where(
          (batch) =>
              query.to == null ||
              (batch.producedAt != null &&
                  !batch.producedAt!.isAfter(query.to!)),
        )
        .toList(growable: false);
    return ProductionBatchPage(
      batches: filtered,
      page: query.page,
      pageSize: query.pageSize,
      total: filtered.length,
      totalPages: filtered.isEmpty ? 0 : 1,
    );
  }

  @override
  Future<ProductionBatch> getBatch(String id) async {
    return batches.firstWhere((batch) => batch.id == id);
  }

  @override
  Future<ProductionBatch> createBatch({
    required String productId,
    required double plannedQuantity,
    String? recipeVersionId,
    String? notes,
  }) async {
    createCalled = true;
    createdRecipeVersionId = recipeVersionId;
    final batch = testBatch(
      id: 'batch-${batches.length + 1}',
      batchCode: 'BATCH-00000${batches.length + 1}',
      productId: productId,
      plannedQuantity: plannedQuantity,
    );
    batches.add(batch);
    return batch;
  }

  @override
  Future<ProductionBatch> updateBatch(
    String id, {
    double? plannedQuantity,
    double? actualQuantity,
    double? wastageQuantity,
    String? notes,
  }) async {
    updatedId = id;
    lastUpdatePlanned = plannedQuantity;
    final index = batches.indexWhere((batch) => batch.id == id);
    final current = batches[index];
    final updated = testBatch(
      id: current.id,
      batchCode: current.batchCode,
      productId: current.productId,
      productName: current.productName,
      bakerId: current.bakerId,
      status: current.status,
      plannedQuantity: plannedQuantity ?? current.plannedQuantity,
      actualQuantity: actualQuantity ?? current.actualQuantity,
      wastageQuantity: wastageQuantity ?? current.wastageQuantity,
      consumptions: current.consumptions,
    );
    batches[index] = updated;
    return updated;
  }

  @override
  Future<ProductionBatch> startBatch(String id) async {
    startedId = id;
    final index = batches.indexWhere((batch) => batch.id == id);
    final current = batches[index];
    final updated = testBatch(
      id: current.id,
      batchCode: current.batchCode,
      productId: current.productId,
      productName: current.productName,
      bakerId: current.bakerId,
      status: ProductionBatchStatus.inProgress,
      plannedQuantity: current.plannedQuantity,
      consumptions: current.consumptions,
    );
    batches[index] = updated;
    return updated;
  }

  @override
  Future<ProductionBatch> saveConsumptions(
    String id,
    List<ConsumptionInput> items,
  ) async {
    lastConsumptions = items;
    final index = batches.indexWhere((batch) => batch.id == id);
    final current = batches[index];
    final updated = testBatch(
      id: current.id,
      batchCode: current.batchCode,
      productId: current.productId,
      productName: current.productName,
      bakerId: current.bakerId,
      status: current.status,
      plannedQuantity: current.plannedQuantity,
      consumptions: [
        for (final item in items)
          BatchConsumption(
            id: 'consumption-${item.ingredientId}',
            ingredientId: item.ingredientId,
            ingredientName: 'Bread Flour',
            unitOfMeasure: 'kg',
            quantityUsed: item.quantityUsed,
          ),
      ],
    );
    batches[index] = updated;
    return updated;
  }

  @override
  Future<ProductionBatch> completeBatch(
    String id, {
    required double actualQuantity,
    required double wastageQuantity,
    String? notes,
  }) async {
    completedId = id;
    lastActual = actualQuantity;
    lastWastage = wastageQuantity;
    final index = batches.indexWhere((batch) => batch.id == id);
    final current = batches[index];
    final updated = testBatch(
      id: current.id,
      batchCode: current.batchCode,
      productId: current.productId,
      productName: current.productName,
      bakerId: current.bakerId,
      status: ProductionBatchStatus.completed,
      plannedQuantity: current.plannedQuantity,
      actualQuantity: actualQuantity,
      wastageQuantity: wastageQuantity,
      consumptions: current.consumptions,
    );
    batches[index] = updated;
    return updated;
  }

  @override
  Future<ProductionBatch> cancelBatch(String id, {String? reason}) async {
    cancelledId = id;
    final index = batches.indexWhere((batch) => batch.id == id);
    final current = batches[index];
    final updated = testBatch(
      id: current.id,
      batchCode: current.batchCode,
      productId: current.productId,
      productName: current.productName,
      bakerId: current.bakerId,
      status: ProductionBatchStatus.cancelled,
      plannedQuantity: current.plannedQuantity,
      consumptions: current.consumptions,
    );
    batches[index] = updated;
    return updated;
  }
}

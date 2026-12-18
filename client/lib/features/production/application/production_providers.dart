import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/inventory_models.dart';
import '../data/disabled_production_repository.dart';
import '../data/supabase_production_repository.dart';
import '../domain/production_models.dart';
import '../domain/production_repository.dart';

final productionRepositoryProvider = Provider<ProductionRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledProductionRepository();
  }
  return SupabaseProductionRepository(api);
});

final productionBatchesProvider = FutureProvider.autoDispose
    .family<ProductionBatchPage, ProductionQuery>((ref, query) {
      return ref.watch(productionRepositoryProvider).listBatches(query);
    });

final productionBatchProvider = FutureProvider.autoDispose
    .family<ProductionBatch, String>((ref, id) {
      return ref.watch(productionRepositoryProvider).getBatch(id);
    });

class ProductionOverview {
  const ProductionOverview({
    required this.todayBatches,
    required this.recentBatches,
    required this.pendingBatches,
    required this.lowStockIngredients,
  });

  final List<ProductionBatch> todayBatches;
  final List<ProductionBatch> recentBatches;
  final List<ProductionBatch> pendingBatches;
  final List<Ingredient> lowStockIngredients;

  List<ProductionBatch> get completedToday => todayBatches
      .where((batch) => batch.status == ProductionBatchStatus.completed)
      .toList(growable: false);

  double get actualProducedToday =>
      completedToday.fold(0, (total, batch) => total + batch.actualQuantity);

  double get wastageToday =>
      completedToday.fold(0, (total, batch) => total + batch.wastageQuantity);

  int get productsProducedToday =>
      completedToday.map((batch) => batch.productId).toSet().length;

  bool get isEmpty =>
      todayBatches.isEmpty &&
      pendingBatches.isEmpty &&
      lowStockIngredients.isEmpty &&
      recentBatches.isEmpty;
}

final productionOverviewProvider =
    FutureProvider.autoDispose<ProductionOverview>((ref) async {
      final production = ref.watch(productionRepositoryProvider);
      final inventory = ref.watch(inventoryRepositoryProvider);

      final batchesPage = await production.listBatches(
        const ProductionQuery(pageSize: 100),
      );
      final lowStock = await inventory.listIngredients(
        const IngredientQuery(isActive: true, lowStock: true),
      );

      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final today = batchesPage.batches
          .where((batch) {
            final produced = batch.producedAt?.toLocal();
            return produced != null &&
                !produced.isBefore(startOfDay) &&
                produced.isBefore(endOfDay);
          })
          .toList(growable: false);

      final pending = batchesPage.batches
          .where(
            (batch) =>
                batch.status == ProductionBatchStatus.draft ||
                batch.status == ProductionBatchStatus.inProgress,
          )
          .toList(growable: false);

      final recent = [...batchesPage.batches]
        ..sort((a, b) {
          final left = a.producedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final right = b.producedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return right.compareTo(left);
        });

      return ProductionOverview(
        todayBatches: today,
        recentBatches: recent.take(5).toList(growable: false),
        pendingBatches: pending,
        lowStockIngredients: lowStock,
      );
    });

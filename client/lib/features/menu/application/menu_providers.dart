import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/disabled_menu_repository.dart';
import '../data/supabase_menu_repository.dart';
import '../domain/menu_models.dart';
import '../domain/menu_repository.dart';

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledMenuRepository();
  }
  return SupabaseMenuRepository(api);
});

/// Categories for the selected department, or the whole catalog when null.
final menuCategoriesProvider = FutureProvider.autoDispose
    .family<List<MenuCategory>, MenuDepartment?>((ref, department) {
      return ref
          .watch(menuRepositoryProvider)
          .listCategories(department: department);
    });

final menuProductsProvider = FutureProvider.autoDispose
    .family<MenuProductPage, MenuProductQuery>((ref, query) {
      return ref.watch(menuRepositoryProvider).listProducts(query);
    });

final menuProductProvider = FutureProvider.autoDispose
    .family<MenuProduct, String>((ref, id) {
      return ref.watch(menuRepositoryProvider).getProduct(id);
    });

final productHistoryProvider = FutureProvider.autoDispose
    .family<List<ProductHistoryEntry>, String>((ref, id) {
      return ref.watch(menuRepositoryProvider).getHistory(id);
    });

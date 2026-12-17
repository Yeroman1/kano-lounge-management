import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/domain/app_role.dart';
import '../application/menu_providers.dart';
import '../domain/menu_models.dart';
import 'widgets/menu_states.dart';

class RoleMenuScreen extends ConsumerStatefulWidget {
  const RoleMenuScreen({super.key, required this.role});

  final AppRole role;

  @override
  ConsumerState<RoleMenuScreen> createState() => _RoleMenuScreenState();
}

class _RoleMenuScreenState extends ConsumerState<RoleMenuScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _search = '';
  String? _categoryId;

  MenuDepartment? get _department {
    return switch (widget.role) {
      AppRole.baker || AppRole.bakeryCashier => MenuDepartment.bakery,
      AppRole.drinksCashier => MenuDepartment.drinks,
      AppRole.waiter || AppRole.admin => null,
    };
  }

  MenuProductQuery get _query {
    return MenuProductQuery(
      search: _search.isEmpty ? null : _search,
      categoryId: _categoryId,
      department: _department,
      pageSize: 100,
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() => _search = value.trim());
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(menuProductsProvider);
    ref.invalidate(menuCategoriesProvider);
    await ref.read(menuProductsProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final products = ref.watch(menuProductsProvider(_query));
    final categories = ref.watch(menuCategoriesProvider(_department));

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.role.label} menu'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go(widget.role.dashboardPath),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(menuProductsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Search the menu',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            categories.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (items) {
                if (items.isEmpty) {
                  return const SizedBox.shrink();
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: const Text('All categories'),
                          selected: _categoryId == null,
                          onSelected: (_) => setState(() => _categoryId = null),
                        ),
                      ),
                      for (final category in items)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(category.name),
                            selected: _categoryId == category.id,
                            onSelected: (selected) {
                              setState(() {
                                _categoryId = selected ? category.id : null;
                              });
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            products.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => MenuErrorState(
                message: friendlyMenuError(error),
                onRetry: () => ref.invalidate(menuProductsProvider),
              ),
              data: (page) {
                if (page.products.isEmpty) {
                  return MenuEmptyState(
                    title: 'Nothing on the menu yet',
                    message: _search.isEmpty
                        ? 'The administrator has not published products for this view.'
                        : 'No products match your search.',
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${page.total} ${page.total == 1 ? 'product' : 'products'}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final product in page.products) ...[
                      _ReadOnlyProductCard(product: product),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyProductCard extends StatelessWidget {
  const _ReadOnlyProductCard({required this.product});

  final MenuProduct product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductThumbnail(imageUrl: product.imageUrl, size: 72),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, style: theme.textTheme.titleMedium),
                  if (product.category != null)
                    Text(
                      '${product.category!.name} • ${product.category!.department.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (product.description != null &&
                      product.description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      product.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.priceLabel,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      MenuTag(
                        label: product.isAvailable
                            ? 'Available'
                            : 'Unavailable',
                        background: product.isAvailable
                            ? colorScheme.secondaryContainer
                            : colorScheme.errorContainer,
                        foreground: product.isAvailable
                            ? colorScheme.onSecondaryContainer
                            : colorScheme.onErrorContainer,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

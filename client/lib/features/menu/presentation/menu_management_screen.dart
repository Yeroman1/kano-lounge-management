import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../application/menu_providers.dart';
import '../domain/menu_models.dart';
import 'widgets/confirm_action_dialog.dart';
import 'widgets/menu_states.dart';

class _MenuSortOption {
  const _MenuSortOption(this.label, this.sortBy, this.sortDir);

  final String label;
  final String sortBy;
  final String sortDir;

  String get value => '$sortBy:$sortDir';
}

const _menuSortOptions = <_MenuSortOption>[
  _MenuSortOption('Name (A-Z)', 'name', 'asc'),
  _MenuSortOption('Name (Z-A)', 'name', 'desc'),
  _MenuSortOption('Price (low to high)', 'price', 'asc'),
  _MenuSortOption('Price (high to low)', 'price', 'desc'),
  _MenuSortOption('Newest first', 'createdAt', 'desc'),
  _MenuSortOption('Oldest first', 'createdAt', 'asc'),
  _MenuSortOption('Recently updated', 'updatedAt', 'desc'),
  _MenuSortOption('Active first', 'active', 'desc'),
  _MenuSortOption('Available first', 'availability', 'desc'),
];

class MenuManagementScreen extends ConsumerStatefulWidget {
  const MenuManagementScreen({super.key});

  @override
  ConsumerState<MenuManagementScreen> createState() =>
      _MenuManagementScreenState();
}

class _MenuManagementScreenState extends ConsumerState<MenuManagementScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _search = '';
  String _department = 'all';
  String _categoryFilter = 'all';
  int _statusFilter = -1;
  String _sortBy = 'name';
  String _sortDir = 'asc';
  int _page = 1;
  String? _busyProductId;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  MenuProductQuery get _query {
    return MenuProductQuery(
      search: _search.isEmpty ? null : _search,
      categoryId: _categoryFilter == 'all' ? null : _categoryFilter,
      department: MenuDepartment.fromWire(_department),
      isActive: switch (_statusFilter) {
        1 => true,
        0 => false,
        _ => null,
      },
      sortBy: _sortBy,
      sortDir: _sortDir,
      page: _page,
      pageSize: _pageSize,
    );
  }

  void _selectSort(String value) {
    final parts = value.split(':');
    if (parts.length != 2) {
      return;
    }
    setState(() {
      _sortBy = parts[0];
      _sortDir = parts[1];
      _page = 1;
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _search = value.trim();
        _page = 1;
      });
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(menuProductsProvider);
    await ref.read(menuProductsProvider(_query).future);
  }

  Future<void> _toggleAvailability(MenuProduct product) async {
    final markUnavailable = product.isAvailable;
    final confirmed = await showMenuConfirmDialog(
      context,
      title: markUnavailable
          ? 'Mark product unavailable?'
          : 'Mark product available?',
      message: markUnavailable
          ? '${product.name} will be hidden from waiter ordering until it is marked available again.'
          : '${product.name} will become available for waiter ordering.',
      confirmLabel: markUnavailable ? 'Mark unavailable' : 'Mark available',
      destructive: markUnavailable,
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _busyProductId = product.id);
    try {
      await ref
          .read(menuRepositoryProvider)
          .setProductAvailability(product.id, !product.isAvailable);
      if (!mounted) {
        return;
      }
      ref.invalidate(menuProductsProvider);
      _showMessage(
        context,
        product.isAvailable
            ? '${product.name} marked unavailable.'
            : '${product.name} marked available.',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _busyProductId = null);
      }
    }
  }

  Future<void> _toggleActive(MenuProduct product) async {
    final deactivate = product.isActive;
    final confirmed = await showMenuConfirmDialog(
      context,
      title: deactivate ? 'Deactivate product?' : 'Activate product?',
      message: deactivate
          ? '${product.name} will be hidden from operational menus. Historical order records are preserved.'
          : '${product.name} will be published to the roles that can see its department.',
      confirmLabel: deactivate ? 'Deactivate' : 'Activate',
      destructive: deactivate,
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _busyProductId = product.id);
    try {
      await ref
          .read(menuRepositoryProvider)
          .setProductStatus(product.id, !product.isActive);
      if (!mounted) {
        return;
      }
      ref.invalidate(menuProductsProvider);
      ref.invalidate(menuCategoriesProvider);
      _showMessage(
        context,
        product.isActive
            ? '${product.name} deactivated.'
            : '${product.name} activated.',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _busyProductId = null);
      }
    }
  }

  void _handleError(Object error) {
    _showMessage(context, friendlyMenuError(error));
    if (menuErrorRequiresSignOut(error)) {
      ref.read(authControllerProvider.notifier).signOut();
    }
  }

  void _showMessage(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(menuProductsProvider(_query));
    final categories = ref.watch(menuCategoriesProvider(null));
    final categoryItems = categories.valueOrNull ?? const <MenuCategory>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu management'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go('/admin'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Manage categories',
            onPressed: () => context.go('/admin/menu/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(menuProductsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/admin/menu/new'),
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Search products',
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
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _department,
                    decoration: const InputDecoration(labelText: 'Department'),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('All departments'),
                      ),
                      DropdownMenuItem(value: 'bakery', child: Text('Bakery')),
                      DropdownMenuItem(value: 'drinks', child: Text('Drinks')),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() {
                        _department = value;
                        _categoryFilter = 'all';
                        _page = 1;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: -1, child: Text('All statuses')),
                      DropdownMenuItem(value: 1, child: Text('Active')),
                      DropdownMenuItem(value: 0, child: Text('Inactive')),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() {
                        _statusFilter = value;
                        _page = 1;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(_categoryFilter),
                    initialValue: _categoryFilter,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('All categories'),
                      ),
                      for (final category in categoryItems)
                        DropdownMenuItem(
                          value: category.id,
                          child: Text(
                            category.isActive
                                ? category.name
                                : '${category.name} (inactive)',
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _categoryFilter = value ?? 'all';
                        _page = 1;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: '$_sortBy:$_sortDir',
                    decoration: const InputDecoration(labelText: 'Sort'),
                    isExpanded: true,
                    items: [
                      for (final option in _menuSortOptions)
                        DropdownMenuItem(
                          value: option.value,
                          child: Text(option.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        _selectSort(value);
                      }
                    },
                  ),
                ),
              ],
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
                final hasFilters =
                    _search.isNotEmpty ||
                    _department != 'all' ||
                    _categoryFilter != 'all' ||
                    _statusFilter != -1;

                if (page.products.isEmpty) {
                  return MenuEmptyState(
                    title: 'No products found',
                    message: hasFilters
                        ? 'Try changing the search or filters.'
                        : 'Add the first product to start building the central menu.',
                    action: hasFilters
                        ? null
                        : FilledButton.icon(
                            onPressed: () => context.go('/admin/menu/new'),
                            icon: const Icon(Icons.add),
                            label: const Text('Add product'),
                          ),
                  );
                }

                return Column(
                  children: [
                    for (final product in page.products) ...[
                      _ProductCard(
                        product: product,
                        busy: _busyProductId == product.id,
                        onEdit: () =>
                            context.go('/admin/menu/${product.id}/edit'),
                        onToggleActive: () => _toggleActive(product),
                        onToggleAvailability: () =>
                            _toggleAvailability(product),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (page.totalPages > 1) ...[
                      const SizedBox(height: 8),
                      _PaginationBar(
                        page: page.page,
                        totalPages: page.totalPages,
                        total: page.total,
                        onPrevious: page.page <= 1
                            ? null
                            : () => setState(() => _page = page.page - 1),
                        onNext: page.page >= page.totalPages
                            ? null
                            : () => setState(() => _page = page.page + 1),
                      ),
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

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.busy,
    required this.onEdit,
    required this.onToggleActive,
    required this.onToggleAvailability,
  });

  final MenuProduct product;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onToggleAvailability;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProductThumbnail(imageUrl: product.imageUrl, size: 72),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.name,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          PopupMenuButton<_ProductAction>(
                            tooltip: 'Product actions',
                            enabled: !busy,
                            onSelected: (action) {
                              switch (action) {
                                case _ProductAction.edit:
                                  onEdit();
                                case _ProductAction.toggleActive:
                                  onToggleActive();
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: _ProductAction.edit,
                                child: Text('Edit product'),
                              ),
                              PopupMenuItem(
                                value: _ProductAction.toggleActive,
                                child: Text(
                                  product.isActive
                                      ? 'Deactivate product'
                                      : 'Activate product',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Text(
                        product.category == null
                            ? 'No category'
                            : '${product.category!.name} • ${product.category!.department.label}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.priceLabel,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          MenuTag(
                            label: product.isActive ? 'Active' : 'Inactive',
                            background: product.isActive
                                ? colorScheme.tertiaryContainer
                                : colorScheme.errorContainer,
                            foreground: product.isActive
                                ? colorScheme.onTertiaryContainer
                                : colorScheme.onErrorContainer,
                          ),
                          MenuTag(
                            label: product.isAvailable
                                ? 'Available'
                                : 'Unavailable',
                            background: product.isAvailable
                                ? colorScheme.secondaryContainer
                                : colorScheme.surfaceContainerHighest,
                            foreground: product.isAvailable
                                ? colorScheme.onSecondaryContainer
                                : colorScheme.onSurfaceVariant,
                          ),
                          if (product.trackFinishedStock)
                            MenuTag(
                              label: 'Stock tracked',
                              background: colorScheme.primaryContainer,
                              foreground: colorScheme.onPrimaryContainer,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Available to order',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch.adaptive(
                    value: product.isAvailable,
                    onChanged: (_) => onToggleAvailability(),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _ProductAction { edit, toggleActive }

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.page,
    required this.totalPages,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int totalPages;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Page $page of $totalPages • $total products',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Previous page',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Next page',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

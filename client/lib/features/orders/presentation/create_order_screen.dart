import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../../menu/application/menu_providers.dart';
import '../../menu/domain/menu_models.dart';
import '../../menu/presentation/widgets/menu_states.dart';
import '../application/order_providers.dart';
import '../domain/order_models.dart';
import 'widgets/order_states.dart';

class CreateOrderScreen extends ConsumerStatefulWidget {
  const CreateOrderScreen({super.key});

  @override
  ConsumerState<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends ConsumerState<CreateOrderScreen> {
  final _tableController = TextEditingController();
  final _notesController = TextEditingController();
  final _searchController = TextEditingController();
  final Map<String, _CartLine> _cart = {};
  Timer? _searchDebounce;
  String _search = '';
  String? _selectedCategoryId;
  bool _busy = false;

  MenuProductQuery get _productQuery => MenuProductQuery(
    search: _search.isEmpty ? null : _search,
    categoryId: _selectedCategoryId,
    isActive: true,
    isAvailable: true,
    pageSize: 100,
  );

  static const _defaultTables = [
    'Table 1',
    'Table 2',
    'Table 3',
    'Table 4',
    'Table 5',
    'Table 6',
    'Table 7',
    'Table 8',
  ];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _tableController.dispose();
    _notesController.dispose();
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

  void _changeQuantity(MenuProduct product, double delta) {
    final existing = _cart[product.id];
    final nextQuantity = (existing?.quantity ?? 0) + delta;
    setState(() {
      if (nextQuantity <= 0) {
        _cart.remove(product.id);
        return;
      }
      _cart[product.id] = _CartLine(
        product: product,
        quantity: nextQuantity,
        note: existing?.note,
      );
    });
  }

  void _removeLine(String productId) {
    setState(() => _cart.remove(productId));
  }

  Future<void> _editNote(_CartLine line, StateSetter setSheetState) async {
    final controller = TextEditingController(text: line.note);
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Item note'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'For example: no sugar, extra warm',
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Save note'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note == null || !mounted) {
      return;
    }
    final current = _cart[line.product.id];
    if (current == null) {
      return;
    }
    final trimmed = note.trim();
    setState(() {
      _cart[line.product.id] = _CartLine(
        product: current.product,
        quantity: current.quantity,
        note: trimmed.isEmpty ? null : trimmed,
      );
    });
    setSheetState(() {});
  }

  Future<void> _openCart() async {
    if (_cart.isEmpty) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final lines = _cart.values.toList(growable: false);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Order summary',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final line in lines)
                            _CartLineTile(
                              line: line,
                              onDecrease: () {
                                _changeQuantity(line.product, -1);
                                setSheetState(() {});
                              },
                              onIncrease: () {
                                _changeQuantity(line.product, 1);
                                setSheetState(() {});
                              },
                              onRemove: () {
                                _removeLine(line.product.id);
                                setSheetState(() {});
                              },
                              onEditNote: () => _editNote(line, setSheetState),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Total',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          _cartTotalLabel,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () {
                              Navigator.of(sheetContext).pop();
                              _submit();
                            },
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(_busy ? 'Placing order...' : 'Place order'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) {
      setState(() {});
    }
  }

  String get _cartTotalLabel {
    final total = _cart.values.fold<double>(
      0,
      (sum, line) => sum + line.lineTotal,
    );
    return 'ETB ${total.toStringAsFixed(2)}';
  }

  int get _cartCount => _cart.length;

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    if (_cart.isEmpty) {
      _showMessage('Add at least one product to the order.');
      return;
    }
    final table = _tableController.text.trim();
    if (table.isEmpty) {
      _showMessage('Enter or choose a table for this order.');
      return;
    }

    setState(() => _busy = true);
    try {
      final order = await ref
          .read(orderRepositoryProvider)
          .createOrder(
            CreateOrderInput(
              idempotencyKey: newOrderIdempotencyKey(),
              tableReference: table,
              notes: _notesController.text,
              items: [
                for (final line in _cart.values)
                  CreateOrderItemInput(
                    productId: line.product.id,
                    quantity: line.quantity,
                    itemNote: line.note,
                  ),
              ],
            ),
          );
      ref.invalidate(ordersProvider);
      ref.invalidate(orderProvider);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${order.orderNumber} created.')));
      context.pushReplacement('/waiter/orders/${order.id}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessage(friendlyOrderError(error));
      if (orderErrorRequiresSignOut(error)) {
        ref.read(authControllerProvider.notifier).signOut();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = ref.watch(menuCategoriesProvider(null));
    final products = ref.watch(menuProductsProvider(_productQuery));
    final activeOrders = ref.watch(
      ordersProvider(const OrderListQuery(pageSize: 50)),
    );
    final tableSuggestions = <String>{
      ..._defaultTables,
      for (final order in activeOrders.valueOrNull?.orders ?? const [])
        if (order.tableReference != null &&
            order.tableReference!.trim().isNotEmpty)
          order.tableReference!.trim(),
    }.toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(menuCategoriesProvider);
          ref.invalidate(menuProductsProvider);
          await ref.read(menuProductsProvider(_productQuery).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            Text('Order details', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _tableController,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Table',
                hintText: 'Type a table or choose a suggestion',
                prefixIcon: const Icon(Icons.table_restaurant_outlined),
                suffixIcon: PopupMenuButton<String>(
                  tooltip: 'Table suggestions',
                  onSelected: (value) {
                    _tableController.text = value;
                    _tableController.selection = TextSelection.collapsed(
                      offset: value.length,
                    );
                  },
                  itemBuilder: (context) => [
                    for (final table in tableSuggestions)
                      PopupMenuItem(value: table, child: Text(table)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLength: 1000,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Order notes (optional)',
                hintText: 'Allergies, service notes, or special requests',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
            const SizedBox(height: 8),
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
                final active = items
                    .where((category) => category.isActive)
                    .toList(growable: false);
                if (active.isEmpty) {
                  return const SizedBox.shrink();
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: _selectedCategoryId == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = null),
                      ),
                      const SizedBox(width: 8),
                      for (final category in active) ...[
                        ChoiceChip(
                          label: Text(category.name),
                          selected: _selectedCategoryId == category.id,
                          onSelected: (_) => setState(
                            () => _selectedCategoryId =
                                _selectedCategoryId == category.id
                                ? null
                                : category.id,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            products.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => OrderErrorState(
                message: friendlyMenuError(error),
                onRetry: () => ref.invalidate(menuProductsProvider),
              ),
              data: (page) {
                if (page.products.isEmpty) {
                  return OrderEmptyState(
                    icon: Icons.restaurant_menu,
                    title: 'No available products',
                    message: _search.isEmpty
                        ? 'An administrator needs to publish available menu products first.'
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
                      _OrderProductCard(
                        product: product,
                        quantity: _cart[product.id]?.quantity ?? 0,
                        onAdd: () => _changeQuantity(product, 1),
                        onDecrease: () => _changeQuantity(product, -1),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _cartTotalLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    Text(
                      '$_cartCount ${_cartCount == 1 ? 'item' : 'items'} selected',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _busy || _cart.isEmpty ? null : _openCart,
                icon: const Icon(Icons.shopping_bag_outlined),
                label: Text(_busy ? 'Placing...' : 'Review order'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartLine {
  const _CartLine({
    required this.product,
    required this.quantity,
    required this.note,
  });

  final MenuProduct product;
  final double quantity;
  final String? note;

  double get lineTotal => product.unitPrice * quantity;

  String get quantityLabel {
    if (quantity == quantity.roundToDouble()) {
      return quantity.toStringAsFixed(0);
    }
    return quantity.toString();
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.line,
    required this.onDecrease,
    required this.onIncrease,
    required this.onRemove,
    required this.onEditNote,
  });

  final _CartLine line;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onRemove;
  final VoidCallback onEditNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(line.product.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ETB ${line.lineTotal.toStringAsFixed(2)}'
            '${line.note == null ? '' : ' • ${line.note}'}',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: onEditNote,
                icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                label: Text(line.note == null ? 'Add note' : 'Edit note'),
              ),
              TextButton.icon(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Decrease quantity',
            onPressed: onDecrease,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text(line.quantityLabel, style: theme.textTheme.titleMedium),
          IconButton(
            tooltip: 'Increase quantity',
            onPressed: onIncrease,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

class _OrderProductCard extends StatelessWidget {
  const _OrderProductCard({
    required this.product,
    required this.quantity,
    required this.onAdd,
    required this.onDecrease,
  });

  final MenuProduct product;
  final double quantity;
  final VoidCallback onAdd;
  final VoidCallback onDecrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductThumbnail(imageUrl: product.imageUrl, size: 64),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, style: theme.textTheme.titleMedium),
                  if (product.category != null)
                    Text(
                      '${product.category!.name} • '
                      '${product.category!.department.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    product.priceLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (quantity == 0)
              FilledButton.tonalIcon(
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Decrease quantity',
                    onPressed: onDecrease,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    quantity == quantity.roundToDouble()
                        ? quantity.toStringAsFixed(0)
                        : quantity.toString(),
                    style: theme.textTheme.titleMedium,
                  ),
                  IconButton(
                    tooltip: 'Increase quantity',
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

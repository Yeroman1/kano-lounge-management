import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/idempotency_key.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/domain/auth_failures.dart';
import '../../menu/presentation/widgets/confirm_action_dialog.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';

class IngredientManagementScreen extends ConsumerStatefulWidget {
  const IngredientManagementScreen({super.key, required this.role});

  final AppRole role;

  @override
  ConsumerState<IngredientManagementScreen> createState() =>
      _IngredientManagementScreenState();
}

class _IngredientManagementScreenState
    extends ConsumerState<IngredientManagementScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _search = '';
  String _scope = 'all';
  int _status = -1;
  String _category = 'all';
  bool _lowStockOnly = false;
  String? _busyId;

  bool get _isAdmin => widget.role == AppRole.admin;

  IngredientQuery get _query {
    return IngredientQuery(
      scope: _scope == 'all' ? null : IngredientScope.fromWire(_scope),
      isActive: switch (_status) {
        1 => true,
        0 => false,
        _ => null,
      },
      lowStock: _lowStockOnly,
      search: _search.isEmpty ? null : _search,
      categoryId: _category == 'all' ? null : _category,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() => _search = value.trim());
    });
  }

  void _handleError(Object error) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    if (_requiresSignOut(error)) {
      ref.read(authControllerProvider.notifier).signOut();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(ingredientsProvider);
    await ref.read(ingredientsProvider(_query).future);
  }

  Future<void> _runAction(String id, Future<void> Function() action) async {
    setState(() => _busyId = id);
    try {
      await action();
      if (!mounted) {
        return;
      }
      ref.invalidate(ingredientsProvider);
      ref.invalidate(ingredientMovementsProvider);
    } catch (error) {
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
      }
    }
  }

  Future<void> _openEditor([Ingredient? ingredient]) async {
    final categories = await ref.read(
      inventoryCategoriesProvider(const InventoryCategoryQuery()).future,
    );
    if (!mounted) {
      return;
    }
    final draft = await showDialog<IngredientDraft>(
      context: context,
      builder: (context) => _IngredientEditorDialog(
        ingredient: ingredient,
        categories: categories,
      ),
    );
    if (draft == null || !mounted) {
      return;
    }

    await _runAction(ingredient?.id ?? 'new', () async {
      final repository = ref.read(inventoryRepositoryProvider);
      if (ingredient == null) {
        await repository.createIngredient(draft.toInput());
      } else {
        await repository.updateIngredient(ingredient.id, draft.toInput());
      }
      if (mounted) {
        _showMessage(
          ingredient == null ? 'Ingredient created.' : 'Ingredient updated.',
        );
      }
    });
  }

  Future<void> _recordPurchase(Ingredient ingredient) async {
    final values = await showDialog<_PurchaseValues>(
      context: context,
      builder: (context) => _PurchaseDialog(ingredient: ingredient),
    );
    if (values == null || !mounted) {
      return;
    }

    await _runAction(ingredient.id, () async {
      final result = await ref
          .read(inventoryRepositoryProvider)
          .recordReceipt(
            ingredient.id,
            StockReceiptInput(
              quantity: values.quantity,
              notes: values.reason,
              idempotencyKey: values.idempotencyKey,
            ),
          );
      if (mounted) {
        _showMessage(
          result.replayed
              ? 'Receipt already recorded for ${ingredient.name}.'
              : 'Purchase recorded for ${ingredient.name}.',
        );
      }
    });
  }

  Future<void> _adjustStock(Ingredient ingredient) async {
    final values = await showDialog<_AdjustmentValues>(
      context: context,
      builder: (context) => _AdjustmentDialog(ingredient: ingredient),
    );
    if (values == null || !mounted) {
      return;
    }

    await _runAction(ingredient.id, () async {
      await ref
          .read(inventoryRepositoryProvider)
          .adjustIngredientStock(
            ingredient.id,
            StockAdjustmentInput(
              mode: values.mode,
              type: values.type,
              quantity: values.quantity,
              reason: values.reason,
              idempotencyKey: values.idempotencyKey,
            ),
          );
      if (mounted) {
        _showMessage(
          values.type == AdjustmentType.wastage
              ? 'Wastage recorded for ${ingredient.name}.'
              : 'Stock adjusted for ${ingredient.name}.',
        );
      }
    });
  }

  Future<void> _toggleStatus(Ingredient ingredient) async {
    final deactivate = ingredient.isActive;
    final confirmed = await showMenuConfirmDialog(
      context,
      title: deactivate ? 'Deactivate ingredient?' : 'Activate ingredient?',
      message: deactivate
          ? '${ingredient.name} will be hidden from active ingredient lists. Historical stock movements are preserved.'
          : '${ingredient.name} will become available for recipe and production use.',
      confirmLabel: deactivate ? 'Deactivate' : 'Activate',
      destructive: deactivate,
    );
    if (!confirmed || !mounted) {
      return;
    }

    await _runAction(ingredient.id, () async {
      await ref
          .read(inventoryRepositoryProvider)
          .setIngredientStatus(ingredient.id, !ingredient.isActive);
      if (mounted) {
        _showMessage(
          ingredient.isActive
              ? '${ingredient.name} deactivated.'
              : '${ingredient.name} activated.',
        );
      }
    });
  }

  Future<void> _showHistory(Ingredient ingredient) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _MovementSheet(ingredient: ingredient),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ingredients = ref.watch(ingredientsProvider(_query));
    final categories = ref.watch(
      inventoryCategoriesProvider(
        const InventoryCategoryQuery(isActive: true),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isAdmin ? 'Ingredient management' : 'Ingredients'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go(widget.role.dashboardPath),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(ingredientsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Add ingredient'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Search ingredients',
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
                    initialValue: _scope,
                    decoration: const InputDecoration(labelText: 'Scope'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All scopes')),
                      DropdownMenuItem(value: 'bakery', child: Text('Bakery')),
                      DropdownMenuItem(value: 'drinks', child: Text('Drinks')),
                      DropdownMenuItem(value: 'shared', child: Text('Shared')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _scope = value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                if (_isAdmin)
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: -1, child: Text('All')),
                        DropdownMenuItem(value: 1, child: Text('Active')),
                        DropdownMenuItem(value: 0, child: Text('Inactive')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _status = value);
                        }
                      },
                    ),
                  ),
              ],
            ),
            categories.maybeWhen(
              data: (rows) => rows.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'all',
                            child: Text('All categories'),
                          ),
                          for (final category in rows)
                            DropdownMenuItem(
                              value: category.id,
                              child: Text(category.name),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _category = value);
                          }
                        },
                      ),
                    ),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Low stock only'),
              value: _lowStockOnly,
              onChanged: (value) => setState(() => _lowStockOnly = value),
            ),
            const SizedBox(height: 8),
            ingredients.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _ErrorState(
                message: _friendlyError(error),
                onRetry: () => ref.invalidate(ingredientsProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 36),
                          const SizedBox(height: 12),
                          Text(
                            'No ingredients found',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Adjust the search or filters, or add a new ingredient.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final ingredient in rows) ...[
                      _IngredientCard(
                        ingredient: ingredient,
                        isAdmin: _isAdmin,
                        busy: _busyId == ingredient.id,
                        onEdit: () => _openEditor(ingredient),
                        onPurchase: () => _recordPurchase(ingredient),
                        onAdjust: () => _adjustStock(ingredient),
                        onHistory: () => _showHistory(ingredient),
                        onToggleStatus: () => _toggleStatus(ingredient),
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
    );
  }
}

class _IngredientCard extends StatelessWidget {
  const _IngredientCard({
    required this.ingredient,
    required this.isAdmin,
    required this.busy,
    required this.onEdit,
    required this.onPurchase,
    required this.onAdjust,
    required this.onHistory,
    required this.onToggleStatus,
  });

  final Ingredient ingredient;
  final bool isAdmin;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onPurchase;
  final VoidCallback onAdjust;
  final VoidCallback onHistory;
  final VoidCallback onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ingredient.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  PopupMenuButton<_IngredientAction>(
                    tooltip: 'Ingredient actions',
                    onSelected: (action) {
                      switch (action) {
                        case _IngredientAction.edit:
                          onEdit();
                        case _IngredientAction.purchase:
                          onPurchase();
                        case _IngredientAction.adjust:
                          onAdjust();
                        case _IngredientAction.history:
                          onHistory();
                        case _IngredientAction.toggleStatus:
                          onToggleStatus();
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _IngredientAction.history,
                        child: Text('Movement history'),
                      ),
                      if (isAdmin) ...[
                        const PopupMenuItem(
                          value: _IngredientAction.edit,
                          child: Text('Edit ingredient'),
                        ),
                        const PopupMenuItem(
                          value: _IngredientAction.purchase,
                          child: Text('Record purchase'),
                        ),
                        const PopupMenuItem(
                          value: _IngredientAction.adjust,
                          child: Text('Adjust stock'),
                        ),
                        PopupMenuItem(
                          value: _IngredientAction.toggleStatus,
                          child: Text(
                            ingredient.isActive ? 'Deactivate' : 'Activate',
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
            Text(
              [
                ingredient.departmentScope.label,
                if (ingredient.categoryName != null) ingredient.categoryName!,
                ingredient.unitOfMeasure,
              ].join(' • '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (ingredient.costLabel != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  ingredient.costLabel!,
                  if (ingredient.valueLabel != null)
                    'value ${ingredient.valueLabel}',
                ].join(' • '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _Tag(
                  label: '${ingredient.stockLabel} on hand',
                  background: colors.primaryContainer,
                  foreground: colors.onPrimaryContainer,
                ),
                if (ingredient.isLowStock)
                  _Tag(
                    label: 'Low stock (≤ ${ingredient.thresholdLabel})',
                    background: colors.errorContainer,
                    foreground: colors.onErrorContainer,
                  ),
                _Tag(
                  label: ingredient.isActive ? 'Active' : 'Inactive',
                  background: ingredient.isActive
                      ? colors.tertiaryContainer
                      : colors.surfaceContainerHighest,
                  foreground: ingredient.isActive
                      ? colors.onTertiaryContainer
                      : colors.onSurfaceVariant,
                ),
              ],
            ),
            if (isAdmin) ...[
              const Divider(height: 20),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: busy ? null : onPurchase,
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: const Text('Purchase'),
                  ),
                  TextButton.icon(
                    onPressed: busy ? null : onAdjust,
                    icon: const Icon(Icons.tune, size: 18),
                    label: const Text('Adjust'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _IngredientAction { edit, purchase, adjust, history, toggleStatus }

class _IngredientEditorDialog extends StatefulWidget {
  const _IngredientEditorDialog({this.ingredient, required this.categories});

  final Ingredient? ingredient;
  final List<InventoryCategory> categories;

  @override
  State<_IngredientEditorDialog> createState() =>
      _IngredientEditorDialogState();
}

class _IngredientEditorDialogState extends State<_IngredientEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _threshold;
  late IngredientScope _scope;
  String? _categoryId;

  @override
  void initState() {
    super.initState();
    final ingredient = widget.ingredient;
    _name = TextEditingController(text: ingredient?.name ?? '');
    _unit = TextEditingController(text: ingredient?.unitOfMeasure ?? 'kg');
    _threshold = TextEditingController(
      text: ingredient == null ? '0' : _trim(ingredient.lowStockThreshold),
    );
    _scope = ingredient?.departmentScope ?? IngredientScope.bakery;
    _categoryId = ingredient?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _threshold.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    Navigator.of(context).pop(
      IngredientDraft(
        name: _name.text.trim(),
        departmentScope: _scope,
        unitOfMeasure: _unit.text.trim(),
        lowStockThreshold: double.parse(_threshold.text.trim()),
        categoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.ingredient != null;
    return AlertDialog(
      title: Text(editing ? 'Edit ingredient' : 'Add ingredient'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                textCapitalization: TextCapitalization.words,
                validator: (value) =>
                    (value?.trim().isEmpty ?? true) ? 'Enter a name.' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<IngredientScope>(
                initialValue: _scope,
                decoration: const InputDecoration(labelText: 'Scope'),
                items: [
                  for (final scope in IngredientScope.values)
                    DropdownMenuItem(value: scope, child: Text(scope.label)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _scope = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                decoration: const InputDecoration(
                  labelText: 'Category (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Uncategorized'),
                  ),
                  for (final category in widget.categories)
                    if (category.departmentScope == _scope ||
                        category.departmentScope == IngredientScope.shared ||
                        _scope == IngredientScope.shared)
                      DropdownMenuItem<String?>(
                        value: category.id,
                        child: Text(
                          '${category.name} (${category.departmentScope.label})',
                        ),
                      ),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unit of measure',
                  hintText: 'kg, g, litre, unit',
                ),
                validator: (value) =>
                    (value?.trim().isEmpty ?? true) ? 'Enter a unit.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _threshold,
                decoration: const InputDecoration(
                  labelText: 'Low stock threshold',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) {
                  final parsed = double.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed < 0) {
                    return 'Enter a value of 0 or more.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(editing ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}

class _PurchaseDialog extends StatefulWidget {
  const _PurchaseDialog({required this.ingredient});

  final Ingredient ingredient;

  @override
  State<_PurchaseDialog> createState() => _PurchaseDialogState();
}

class _PurchaseDialogState extends State<_PurchaseDialog> {
  final _quantity = TextEditingController();
  final _reason = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = newIdempotencyKey('purchase');
  }

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Record purchase • ${widget.ingredient.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _quantity,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Quantity (${widget.ingredient.unitOfMeasure})',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final parsed = double.tryParse(value?.trim() ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Enter a quantity greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) {
              return;
            }
            Navigator.of(context).pop(
              _PurchaseValues(
                quantity: double.parse(_quantity.text.trim()),
                reason: _reason.text.trim().isEmpty
                    ? null
                    : _reason.text.trim(),
                idempotencyKey: _idempotencyKey,
              ),
            );
          },
          child: const Text('Record'),
        ),
      ],
    );
  }
}

class _AdjustmentDialog extends StatefulWidget {
  const _AdjustmentDialog({required this.ingredient});

  final Ingredient ingredient;

  @override
  State<_AdjustmentDialog> createState() => _AdjustmentDialogState();
}

class _AdjustmentDialogState extends State<_AdjustmentDialog> {
  late final TextEditingController _quantity;
  final _reason = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late final String _idempotencyKey;
  AdjustmentMode _mode = AdjustmentMode.set;
  AdjustmentType _type = AdjustmentType.adjustment;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = newIdempotencyKey('adjustment');
    _quantity = TextEditingController(
      text: _trim(widget.ingredient.quantityOnHand),
    );
  }

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Adjust stock • ${widget.ingredient.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<AdjustmentType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Operation'),
              items: [
                for (final type in AdjustmentType.values)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setState(() {
                  _type = value;
                  if (value == AdjustmentType.wastage) {
                    _mode = AdjustmentMode.delta;
                    _quantity.text = '';
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AdjustmentMode>(
              key: ValueKey('mode-${_type.name}-${_mode.name}'),
              initialValue: _mode,
              decoration: const InputDecoration(labelText: 'Mode'),
              items: [
                DropdownMenuItem(
                  value: AdjustmentMode.set,
                  enabled: _type == AdjustmentType.adjustment,
                  child: const Text('Set to new quantity'),
                ),
                const DropdownMenuItem(
                  value: AdjustmentMode.delta,
                  child: Text('Add / remove quantity'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _mode = value);
                }
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantity,
              autofocus: true,
              decoration: InputDecoration(
                labelText: _mode == AdjustmentMode.set
                    ? 'New quantity (${widget.ingredient.unitOfMeasure})'
                    : _type == AdjustmentType.wastage
                    ? 'Wasted quantity (${widget.ingredient.unitOfMeasure})'
                    : 'Quantity change (${widget.ingredient.unitOfMeasure})',
                helperText: _mode == AdjustmentMode.delta &&
                        _type == AdjustmentType.adjustment
                    ? 'Positive adds stock, negative removes stock.'
                    : null,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              validator: (value) {
                final parsed = double.tryParse(value?.trim() ?? '');
                if (parsed == null) {
                  return 'Enter a valid number.';
                }
                if (_mode == AdjustmentMode.set && parsed < 0) {
                  return 'Enter a value of 0 or more.';
                }
                if (_mode == AdjustmentMode.delta && parsed == 0) {
                  return 'Enter a non-zero quantity.';
                }
                if (_type == AdjustmentType.wastage && parsed <= 0) {
                  return 'Enter a value greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Reason (required)'),
              validator: (value) =>
                  (value?.trim().isEmpty ?? true) ? 'Enter a reason.' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) {
              return;
            }
            Navigator.of(context).pop(
              _AdjustmentValues(
                mode: _mode,
                type: _type,
                quantity: double.parse(_quantity.text.trim()),
                reason: _reason.text.trim(),
                idempotencyKey: _idempotencyKey,
              ),
            );
          },
          child: Text(_type == AdjustmentType.wastage ? 'Record wastage' : 'Adjust'),
        ),
      ],
    );
  }
}

class _MovementSheet extends ConsumerWidget {
  const _MovementSheet({required this.ingredient});

  final Ingredient ingredient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movements = ref.watch(ingredientMovementsProvider(ingredient.id));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${ingredient.name} movements',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Flexible(
              child: movements.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_friendlyError(error)),
                ),
                data: (rows) {
                  if (rows.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No stock movements yet.'),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final movement = rows[index];
                      final positive = movement.quantityDelta >= 0;
                      return ListTile(
                        dense: true,
                        title: Text(movement.typeLabel),
                        subtitle: Text(
                          [
                            positive
                                ? '+${_trim(movement.quantityDelta)}'
                                : _trim(movement.quantityDelta),
                            'balance ${_trim(movement.balanceAfter)}',
                            if (movement.recordedByName != null)
                              movement.recordedByName!,
                          ].join(' • '),
                        ),
                        trailing: movement.reason == null
                            ? null
                            : SizedBox(
                                width: 120,
                                child: Text(
                                  movement.reason!,
                                  textAlign: TextAlign.end,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class IngredientDraft {
  const IngredientDraft({
    required this.name,
    required this.departmentScope,
    required this.unitOfMeasure,
    required this.lowStockThreshold,
    this.categoryId,
  });

  final String name;
  final IngredientScope departmentScope;
  final String unitOfMeasure;
  final double lowStockThreshold;
  final String? categoryId;

  IngredientInput toInput() {
    return IngredientInput(
      name: name,
      departmentScope: departmentScope,
      unitOfMeasure: unitOfMeasure,
      lowStockThreshold: lowStockThreshold,
      categoryId: categoryId,
    );
  }
}

class _PurchaseValues {
  const _PurchaseValues({
    required this.quantity,
    required this.idempotencyKey,
    this.reason,
  });

  final double quantity;
  final String? reason;
  final String idempotencyKey;
}

class _AdjustmentValues {
  const _AdjustmentValues({
    required this.mode,
    required this.type,
    required this.quantity,
    required this.reason,
    required this.idempotencyKey,
  });

  final AdjustmentMode mode;
  final AdjustmentType type;
  final double quantity;
  final String reason;
  final String idempotencyKey;
}

String _friendlyError(Object error) {
  if (error is AuthFailure) {
    return error.message;
  }
  if (error is AppException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}

bool _requiresSignOut(Object error) {
  final code = error is AuthFailure
      ? error.code
      : error is AppException
      ? error.code
      : null;
  return error is SessionExpiredFailure ||
      code == 'INVALID_TOKEN' ||
      code == 'ACCOUNT_INACTIVE' ||
      code == 'ACCOUNT_NOT_PROVISIONED';
}

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

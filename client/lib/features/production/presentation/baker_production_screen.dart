import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failures.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/inventory_models.dart';
import '../../menu/application/menu_providers.dart';
import '../../menu/domain/menu_models.dart';
import '../../recipes/application/recipe_providers.dart';
import '../application/production_providers.dart';
import '../domain/production_models.dart';

class BakerProductionScreen extends ConsumerStatefulWidget {
  const BakerProductionScreen({super.key});

  @override
  ConsumerState<BakerProductionScreen> createState() =>
      _BakerProductionScreenState();
}

class _BakerProductionScreenState extends ConsumerState<BakerProductionScreen> {
  ProductionBatchStatus? _status;
  String? _busyId;

  ProductionQuery get _query => ProductionQuery(status: _status, pageSize: 50);

  Future<void> _refresh() async {
    ref.invalidate(productionBatchesProvider);
    ref.invalidate(productionOverviewProvider);
    await ref.read(productionBatchesProvider(_query).future);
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

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runAction(String id, Future<void> Function() action) async {
    setState(() => _busyId = id);
    try {
      await action();
      if (!mounted) {
        return;
      }
      ref.invalidate(productionBatchesProvider);
      ref.invalidate(productionBatchProvider);
      ref.invalidate(productionOverviewProvider);
    } catch (error) {
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
      }
    }
  }

  Future<void> _createBatch({MenuProduct? preselected}) async {
    List<MenuProduct> products;
    try {
      final page = await ref.read(
        menuProductsProvider(
          const MenuProductQuery(
            department: MenuDepartment.bakery,
            isActive: true,
            pageSize: 100,
          ),
        ).future,
      );
      products = page.products
          .where((product) => product.trackFinishedStock)
          .toList(growable: false);
    } catch (error) {
      _handleError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    if (products.isEmpty) {
      _showMessage(
        'No tracked bakery products yet. Enable finished stock tracking on a '
        'bakery product first.',
      );
      return;
    }

    final draft = await showDialog<_NewBatchDraft>(
      context: context,
      builder: (context) => _NewBatchDialog(
        products: products,
        initialProductId: preselected?.id,
      ),
    );
    if (draft == null || !mounted) {
      return;
    }

    await _runAction('new', () async {
      final repository = ref.read(productionRepositoryProvider);
      final recipe = await ref
          .read(recipeRepositoryProvider)
          .getByProduct(draft.productId);
      final active = recipe?.activeVersion;

      final batch = await repository.createBatch(
        productId: draft.productId,
        plannedQuantity: draft.plannedQuantity,
        recipeVersionId: active?.id,
        notes: draft.notes,
      );

      if (active != null && active.items.isNotEmpty) {
        await repository.saveConsumptions(batch.id, [
          for (final item in active.items)
            ConsumptionInput(
              ingredientId: item.ingredientId,
              quantityUsed: _round(item.quantity * draft.plannedQuantity),
            ),
        ]);
      }
      if (mounted) {
        ref.invalidate(productionBatchesProvider);
        ref.invalidate(productionOverviewProvider);
        _showMessage('Batch created.');
      }
    });
  }

  Future<void> _editBatch(ProductionBatch batch) async {
    final values = await showDialog<_EditBatchValues>(
      context: context,
      builder: (context) => _EditBatchDialog(batch: batch),
    );
    if (values == null || !mounted) {
      return;
    }

    await _runAction(batch.id, () async {
      await ref
          .read(productionRepositoryProvider)
          .updateBatch(
            batch.id,
            plannedQuantity: values.plannedQuantity,
            notes: values.notes,
          );
      if (mounted) {
        ref.invalidate(productionOverviewProvider);
        _showMessage('${batch.batchCode} updated.');
      }
    });
  }

  Future<void> _startBatch(ProductionBatch batch) async {
    await _runAction(batch.id, () async {
      await ref.read(productionRepositoryProvider).startBatch(batch.id);
      if (mounted) {
        _showMessage('${batch.batchCode} started.');
      }
    });
  }

  Future<void> _cancelBatch(ProductionBatch batch) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _CancelDialog(batch: batch),
    );
    if (reason == null || !mounted) {
      return;
    }

    await _runAction(batch.id, () async {
      await ref
          .read(productionRepositoryProvider)
          .cancelBatch(batch.id, reason: reason);
      if (mounted) {
        _showMessage('${batch.batchCode} cancelled.');
      }
    });
  }

  Future<void> _editConsumptions(ProductionBatch batch) async {
    List<Ingredient> ingredients;
    List<BatchConsumption> initial;
    Map<String, double> prefill;
    try {
      final all = await ref.read(
        ingredientsProvider(const IngredientQuery(isActive: true)).future,
      );
      ingredients = all
          .where((item) => item.departmentScope != IngredientScope.drinks)
          .toList(growable: false);

      if (batch.consumptions.isNotEmpty) {
        initial = batch.consumptions;
        prefill = const {};
      } else if (batch.recipeVersionId != null) {
        final version = await ref.read(
          recipeVersionProvider(batch.recipeVersionId!).future,
        );
        initial = const <BatchConsumption>[];
        prefill = {
          for (final item in version.items)
            item.ingredientId: _round(item.quantity * batch.plannedQuantity),
        };
      } else {
        initial = const <BatchConsumption>[];
        prefill = const {};
      }
    } catch (error) {
      _handleError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    if (ingredients.isEmpty) {
      _showMessage('Add active bakery or shared ingredients first.');
      return;
    }

    final items = await showDialog<List<ConsumptionInput>>(
      context: context,
      builder: (context) => _ConsumptionDialog(
        ingredients: ingredients,
        existing: initial,
        prefill: prefill,
      ),
    );
    if (items == null || !mounted) {
      return;
    }

    await _runAction(batch.id, () async {
      await ref
          .read(productionRepositoryProvider)
          .saveConsumptions(batch.id, items);
      if (mounted) {
        _showMessage('Consumption saved for ${batch.batchCode}.');
      }
    });
  }

  Future<void> _completeBatch(ProductionBatch batch) async {
    final values = await showDialog<_CompleteValues>(
      context: context,
      builder: (context) => _CompleteDialog(batch: batch),
    );
    if (values == null || !mounted) {
      return;
    }

    await _runAction(batch.id, () async {
      await ref
          .read(productionRepositoryProvider)
          .completeBatch(
            batch.id,
            actualQuantity: values.actualQuantity,
            wastageQuantity: values.wastageQuantity,
            notes: values.notes,
          );
      if (mounted) {
        ref.invalidate(productStockProvider);
        _showMessage('${batch.batchCode} completed.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final batches = ref.watch(productionBatchesProvider(_query));
    final auth = ref.watch(authControllerProvider);
    final userId = auth.profile?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bakery production'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go('/baker'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Production history',
            onPressed: () => context.go('/baker/production/history'),
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Ingredients',
            onPressed: () => context.go('/baker/ingredients'),
            icon: const Icon(Icons.inventory_2_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(productionBatchesProvider);
              ref.invalidate(productionOverviewProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busyId == null ? _createBatch : null,
        icon: const Icon(Icons.add),
        label: const Text('New batch'),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            _AvailableProductsSection(
              onStartBatch: (product) => _createBatch(preselected: product),
            ),
            const SizedBox(height: 20),
            Text(
              'Production batches',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ProductionBatchStatus?>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status filter'),
              items: const [
                DropdownMenuItem(value: null, child: Text('All statuses')),
                DropdownMenuItem(
                  value: ProductionBatchStatus.draft,
                  child: Text('Draft'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.inProgress,
                  child: Text('In progress'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.completed,
                  child: Text('Completed'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.cancelled,
                  child: Text('Cancelled'),
                ),
              ],
              onChanged: (value) => setState(() => _status = value),
            ),
            const SizedBox(height: 16),
            batches.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _ErrorCard(
                message: _friendlyError(error),
                onRetry: () => ref.invalidate(productionBatchesProvider),
              ),
              data: (page) {
                if (page.batches.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No production batches yet. Start a batch when you are '
                        'ready to bake.',
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final batch in page.batches) ...[
                      _BatchCard(
                        batch: batch,
                        ownedByMe: userId != null && batch.bakerId == userId,
                        busy: _busyId == batch.id,
                        onStart: () => _startBatch(batch),
                        onEdit: () => _editBatch(batch),
                        onConsumptions: () => _editConsumptions(batch),
                        onComplete: () => _completeBatch(batch),
                        onCancel: () => _cancelBatch(batch),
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

class _BatchCard extends StatelessWidget {
  const _BatchCard({
    required this.batch,
    required this.ownedByMe,
    required this.busy,
    required this.onStart,
    required this.onEdit,
    required this.onConsumptions,
    required this.onComplete,
    required this.onCancel,
  });

  final ProductionBatch batch;
  final bool ownedByMe;
  final bool busy;
  final VoidCallback onStart;
  final VoidCallback onEdit;
  final VoidCallback onConsumptions;
  final VoidCallback onComplete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canEdit = ownedByMe && batch.status.isEditable;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(batch.batchCode, style: theme.textTheme.titleMedium),
                      Text(
                        batch.productName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusChip(status: batch.status),
                if (busy) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text('Planned: ${batch.plannedLabel}'),
            if (batch.status == ProductionBatchStatus.completed) ...[
              Text('Actual: ${batch.actualLabel}'),
              Text('Wastage: ${batch.wastageLabel}'),
            ],
            Text(
              'Production date: ${batch.producedDateLabel}',
              style: theme.textTheme.bodySmall,
            ),
            if (batch.bakerName != null)
              Text(
                'Baker: ${batch.bakerName}',
                style: theme.textTheme.bodySmall,
              ),
            if (batch.notes != null && batch.notes!.isNotEmpty)
              Text(
                batch.notes!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            if (batch.consumptions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final item in batch.consumptions)
                    Chip(
                      label: Text(
                        '${item.ingredientName} • ${item.quantityLabel}',
                      ),
                    ),
                ],
              ),
            ],
            if (canEdit) ...[
              const Divider(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (batch.status == ProductionBatchStatus.draft)
                    FilledButton.icon(
                      onPressed: busy ? null : onStart,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start'),
                    ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onConsumptions,
                    icon: const Icon(Icons.list_alt),
                    label: const Text('Consumption'),
                  ),
                  FilledButton.icon(
                    onPressed: busy ? null : onComplete,
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Complete'),
                  ),
                  TextButton(
                    onPressed: busy ? null : onCancel,
                    child: const Text('Cancel batch'),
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ProductionBatchStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      ProductionBatchStatus.draft => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      ProductionBatchStatus.inProgress => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      ProductionBatchStatus.completed => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      ProductionBatchStatus.cancelled => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}

class _NewBatchDialog extends StatefulWidget {
  const _NewBatchDialog({required this.products, this.initialProductId});

  final List<MenuProduct> products;
  final String? initialProductId;

  @override
  State<_NewBatchDialog> createState() => _NewBatchDialogState();
}

class _NewBatchDialogState extends State<_NewBatchDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _notes = TextEditingController();
  String? _productId;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProductId;
    if (initial != null &&
        widget.products.any((product) => product.id == initial)) {
      _productId = initial;
    }
  }

  @override
  void dispose() {
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New production batch'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _productId,
              decoration: const InputDecoration(labelText: 'Product'),
              items: [
                for (final product in widget.products)
                  DropdownMenuItem(
                    value: product.id,
                    child: Text(product.name),
                  ),
              ],
              validator: (value) => value == null ? 'Select a product.' : null,
              onChanged: (value) => setState(() => _productId = value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantity,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Planned quantity'),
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
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              maxLines: 2,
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
              _NewBatchDraft(
                productId: _productId!,
                plannedQuantity: double.parse(_quantity.text.trim()),
                notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
              ),
            );
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _ConsumptionDialog extends StatefulWidget {
  const _ConsumptionDialog({
    required this.ingredients,
    required this.existing,
    required this.prefill,
  });

  final List<Ingredient> ingredients;
  final List<BatchConsumption> existing;
  final Map<String, double> prefill;

  @override
  State<_ConsumptionDialog> createState() => _ConsumptionDialogState();
}

class _ConsumptionDialogState extends State<_ConsumptionDialog> {
  final Map<String, TextEditingController> _quantities = {};
  final Map<String, bool> _selected = {};

  @override
  void initState() {
    super.initState();
    final existing = <String, double>{
      for (final item in widget.existing) item.ingredientId: item.quantityUsed,
    };
    for (final ingredient in widget.ingredients) {
      final quantity = existing[ingredient.id] ?? widget.prefill[ingredient.id];
      _selected[ingredient.id] = quantity != null;
      _quantities[ingredient.id] = TextEditingController(
        text: quantity == null ? '' : _trim(quantity),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final items = <ConsumptionInput>[];
    for (final ingredient in widget.ingredients) {
      if (_selected[ingredient.id] != true) {
        continue;
      }
      final quantity = double.tryParse(
        _quantities[ingredient.id]?.text.trim() ?? '',
      );
      if (quantity == null || quantity <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Enter a quantity greater than zero for ${ingredient.name}.',
            ),
          ),
        );
        return;
      }
      items.add(
        ConsumptionInput(ingredientId: ingredient.id, quantityUsed: quantity),
      );
    }

    Navigator.of(context).pop(items);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Production consumption'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final ingredient in widget.ingredients) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _selected[ingredient.id] ?? false,
                  title: Text(ingredient.name),
                  subtitle: Text(
                    '${ingredient.stockLabel} on hand • ${ingredient.departmentScope.label}',
                  ),
                  onChanged: (value) {
                    setState(() => _selected[ingredient.id] = value == true);
                  },
                ),
                if (_selected[ingredient.id] == true)
                  TextField(
                    controller: _quantities[ingredient.id],
                    decoration: InputDecoration(
                      labelText: 'Quantity used (${ingredient.unitOfMeasure})',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                const Divider(height: 16),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

class _CompleteDialog extends StatefulWidget {
  const _CompleteDialog({required this.batch});

  final ProductionBatch batch;

  @override
  State<_CompleteDialog> createState() => _CompleteDialogState();
}

class _CompleteDialogState extends State<_CompleteDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _actual;
  late final TextEditingController _wastage;
  final _notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    _actual = TextEditingController(text: _trim(widget.batch.plannedQuantity));
    _wastage = TextEditingController(text: '0');
    _notes.text = widget.batch.notes ?? '';
  }

  @override
  void dispose() {
    _actual.dispose();
    _wastage.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Complete ${widget.batch.batchCode}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _actual,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Actual produced quantity',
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
              controller: _wastage,
              decoration: const InputDecoration(labelText: 'Wastage quantity'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final parsed = double.tryParse(value?.trim() ?? '');
                if (parsed == null || parsed < 0) {
                  return 'Enter a value of 0 or more.';
                }
                final actual = double.tryParse(_actual.text.trim());
                if (actual != null && parsed > actual) {
                  return 'Wastage cannot exceed actual output.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Text(
              'Finished stock will increase by actual output minus wastage.',
              style: Theme.of(context).textTheme.bodySmall,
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
              _CompleteValues(
                actualQuantity: double.parse(_actual.text.trim()),
                wastageQuantity: double.parse(_wastage.text.trim()),
                notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
              ),
            );
          },
          child: const Text('Complete'),
        ),
      ],
    );
  }
}

class _CancelDialog extends StatefulWidget {
  const _CancelDialog({required this.batch});

  final ProductionBatch batch;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cancel ${widget.batch.batchCode}?'),
      content: TextField(
        controller: _reason,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Reason (optional)'),
        maxLines: 2,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep batch'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
          child: const Text('Cancel batch'),
        ),
      ],
    );
  }
}

class _NewBatchDraft {
  const _NewBatchDraft({
    required this.productId,
    required this.plannedQuantity,
    this.notes,
  });

  final String productId;
  final double plannedQuantity;
  final String? notes;
}

class _EditBatchDialog extends StatefulWidget {
  const _EditBatchDialog({required this.batch});

  final ProductionBatch batch;

  @override
  State<_EditBatchDialog> createState() => _EditBatchDialogState();
}

class _EditBatchDialogState extends State<_EditBatchDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _quantity;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    _quantity = TextEditingController(
      text: _trim(widget.batch.plannedQuantity),
    );
    _notes = TextEditingController(text: widget.batch.notes ?? '');
  }

  @override
  void dispose() {
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.batch.batchCode}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _quantity,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Planned quantity'),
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
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              maxLines: 2,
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
              _EditBatchValues(
                plannedQuantity: double.parse(_quantity.text.trim()),
                notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditBatchValues {
  const _EditBatchValues({required this.plannedQuantity, this.notes});

  final double plannedQuantity;
  final String? notes;
}

class _AvailableProductsSection extends ConsumerWidget {
  const _AvailableProductsSection({required this.onStartBatch});

  final void Function(MenuProduct product) onStartBatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(
      menuProductsProvider(
        const MenuProductQuery(
          department: MenuDepartment.bakery,
          isActive: true,
          pageSize: 100,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Available bakery products',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Products come from the central menu. Recipes prefill consumption.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        products.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_friendlyError(error)),
            ),
          ),
          data: (page) {
            final tracked = page.products
                .where((product) => product.trackFinishedStock)
                .toList(growable: false);
            if (tracked.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No tracked bakery products available. An admin must enable '
                    'finished stock tracking on a bakery product.',
                  ),
                ),
              );
            }

            return Card(
              child: Column(
                children: [
                  for (final product in tracked)
                    _ProductRecipeCard(
                      product: product,
                      onStartBatch: () => onStartBatch(product),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ProductRecipeCard extends ConsumerWidget {
  const _ProductRecipeCard({required this.product, required this.onStartBatch});

  final MenuProduct product;
  final VoidCallback onStartBatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipe = ref.watch(productRecipeProvider(product.id));

    final subtitle = recipe.when(
      loading: () => 'Loading recipe…',
      error: (_, _) => 'Recipe unavailable',
      data: (value) {
        if (value == null) {
          return 'No recipe defined';
        }
        final active = value.activeVersion;
        if (active == null) {
          return 'Recipe • no active version';
        }
        return 'Recipe v${active.versionNumber} • ${active.items.length} ingredient${active.items.length == 1 ? '' : 's'}';
      },
    );

    return ListTile(
      title: Text(product.name),
      subtitle: Text(subtitle),
      trailing: FilledButton.tonalIcon(
        onPressed: onStartBatch,
        icon: const Icon(Icons.add),
        label: const Text('Batch'),
      ),
    );
  }
}

class _CompleteValues {
  const _CompleteValues({
    required this.actualQuantity,
    required this.wastageQuantity,
    this.notes,
  });

  final double actualQuantity;
  final double wastageQuantity;
  final String? notes;
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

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

double _round(double value) {
  return (value * 1000).round() / 1000;
}

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

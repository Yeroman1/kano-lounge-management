import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/idempotency_key.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'inventory_ui_helpers.dart';

const _inventoryUnits = ['kg', 'g', 'L', 'ml', 'piece', 'pack', 'bottle'];

class InventoryReceivingScreen extends ConsumerStatefulWidget {
  const InventoryReceivingScreen({super.key});

  @override
  ConsumerState<InventoryReceivingScreen> createState() =>
      _InventoryReceivingScreenState();
}

class _InventoryReceivingScreenState
    extends ConsumerState<InventoryReceivingScreen> {
  String? _ingredientFilter;

  StockReceiptsQuery get _receiptQuery =>
      StockReceiptsQuery(ingredientId: _ingredientFilter, limit: 100);

  @override
  Widget build(BuildContext context) {
    final ingredients = ref.watch(
      ingredientsProvider(const IngredientQuery(isActive: true)),
    );
    final receipts = ref.watch(inventoryReceiptsProvider(_receiptQuery));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock receiving'),
        leading: IconButton(
          tooltip: 'Back to inventory',
          onPressed: () => context.go('/admin/inventory'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventoryReceiptsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _recordReceipt(ingredients.valueOrNull ?? const []),
        icon: const Icon(Icons.add),
        label: const Text('New receipt'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventoryReceiptsProvider);
          ref.invalidate(ingredientsProvider);
          await ref.read(inventoryReceiptsProvider(_receiptQuery).future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            ingredients.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(inventoryErrorText(error)),
              ),
              data: (rows) => DropdownButtonFormField<String?>(
                initialValue: _ingredientFilter,
                decoration: const InputDecoration(
                  labelText: 'Filter by ingredient',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All ingredients'),
                  ),
                  for (final ingredient in rows)
                    DropdownMenuItem<String?>(
                      value: ingredient.id,
                      child: Text(ingredient.name),
                    ),
                ],
                onChanged: (value) {
                  setState(() => _ingredientFilter = value);
                },
              ),
            ),
            const SizedBox(height: 12),
            receipts.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventoryReceiptsProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const InventoryEmptyCard(
                    icon: Icons.move_to_inbox_outlined,
                    title: 'No receipts yet',
                    message:
                        'Record a delivery to increase stock and capture supplier costs.',
                  );
                }
                return Column(
                  children: [
                    for (final receipt in rows) ...[
                      _ReceiptCard(receipt: receipt),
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

  Future<void> _recordReceipt(List<Ingredient> ingredients) async {
    if (ingredients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add an active ingredient before recording a receipt.'),
        ),
      );
      return;
    }
    final request = await showDialog<_ReceiptDraft>(
      context: context,
      builder: (context) => _ReceiptDialog(ingredients: ingredients),
    );
    if (request == null || !mounted) {
      return;
    }
    try {
      final result = await ref
          .read(inventoryRepositoryProvider)
          .recordReceipt(request.ingredientId, request.input);
      if (!mounted) {
        return;
      }
      invalidateInventoryData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.replayed
                ? 'Receipt already recorded; no duplicate stock was added.'
                : 'Receipt recorded for ${result.receipt.ingredientName}.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(inventoryErrorText(error))));
    }
  }
}

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.receipt});

  final StockReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = <String>[
      '${trimInventoryNumber(receipt.quantityReceived)} ${receipt.unitOfMeasure}',
      'base ${trimInventoryNumber(receipt.baseQuantity)} ${receipt.ingredientUnit}',
      if (receipt.supplierName != null) receipt.supplierName!,
      formatInventoryDateTime(receipt.receivedAt),
    ];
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
                    receipt.ingredientName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (receipt.isPartialDelivery)
                  const Chip(label: Text('Partial')),
              ],
            ),
            const SizedBox(height: 4),
            Text(details.join(' • '), style: theme.textTheme.bodySmall),
            if (receipt.totalCostEtb != null) ...[
              const SizedBox(height: 4),
              Text(
                'Cost ETB ${trimInventoryNumber(receipt.totalCostEtb!)}'
                '${receipt.unitCostEtb == null ? '' : ' • unit cost ETB ${trimInventoryNumber(receipt.unitCostEtb!)}/${receipt.ingredientUnit}'}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (receipt.deliveryReference != null ||
                receipt.notes != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (receipt.deliveryReference != null)
                    'Ref: ${receipt.deliveryReference}',
                  if (receipt.notes != null) receipt.notes!,
                ].join(' • '),
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Received by ${receipt.receivedByName ?? 'Unknown'}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptDraft {
  const _ReceiptDraft({required this.ingredientId, required this.input});

  final String ingredientId;
  final StockReceiptInput input;
}

class _ReceiptDialog extends StatefulWidget {
  const _ReceiptDialog({required this.ingredients});

  final List<Ingredient> ingredients;

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _supplier = TextEditingController();
  final _totalCost = TextEditingController();
  final _deliveryReference = TextEditingController();
  final _notes = TextEditingController();
  late final String _idempotencyKey;
  late String _ingredientId;
  late String _unit;
  bool _isPartial = false;

  Ingredient get _selectedIngredient => widget.ingredients.firstWhere(
    (ingredient) => ingredient.id == _ingredientId,
  );

  @override
  void initState() {
    super.initState();
    _idempotencyKey = newIdempotencyKey('receipt');
    _ingredientId = widget.ingredients.first.id;
    _unit = widget.ingredients.first.unitOfMeasure;
  }

  @override
  void dispose() {
    _quantity.dispose();
    _supplier.dispose();
    _totalCost.dispose();
    _deliveryReference.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final totalCostText = _totalCost.text.trim();
    Navigator.of(context).pop(
      _ReceiptDraft(
        ingredientId: _ingredientId,
        input: StockReceiptInput(
          quantity: double.parse(_quantity.text.trim()),
          unit: _unit,
          supplierName: _supplier.text.trim().isEmpty
              ? null
              : _supplier.text.trim(),
          totalCostEtb: totalCostText.isEmpty
              ? null
              : double.tryParse(totalCostText),
          deliveryReference: _deliveryReference.text.trim().isEmpty
              ? null
              : _deliveryReference.text.trim(),
          isPartialDelivery: _isPartial,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          idempotencyKey: _idempotencyKey,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final units = {
      ..._inventoryUnits,
      _selectedIngredient.unitOfMeasure,
    }.toList(growable: false);
    return AlertDialog(
      title: const Text('Record stock receipt'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _ingredientId,
                  decoration: const InputDecoration(labelText: 'Ingredient'),
                  items: [
                    for (final ingredient in widget.ingredients)
                      DropdownMenuItem(
                        value: ingredient.id,
                        child: Text(
                          '${ingredient.name} (${ingredient.stockLabel})',
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      _ingredientId = value;
                      _unit = _selectedIngredient.unitOfMeasure;
                    });
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantity,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Quantity received',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (value) {
                          final parsed = double.tryParse(value?.trim() ?? '');
                          if (parsed == null || parsed <= 0) {
                            return 'Enter a value greater than zero.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_ingredientId),
                        initialValue: _unit,
                        decoration: const InputDecoration(labelText: 'Unit'),
                        items: [
                          for (final unit in units)
                            DropdownMenuItem(value: unit, child: Text(unit)),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _unit = value);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _supplier,
                  decoration: const InputDecoration(
                    labelText: 'Supplier (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _totalCost,
                  decoration: const InputDecoration(
                    labelText: 'Total cost ETB (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return null;
                    }
                    final parsed = double.tryParse(text);
                    if (parsed == null || parsed < 0) {
                      return 'Enter a cost of 0 or more.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _deliveryReference,
                  decoration: const InputDecoration(
                    labelText: 'Delivery reference (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Partial delivery'),
                  value: _isPartial,
                  onChanged: (value) => setState(() => _isPartial = value),
                ),
                TextFormField(
                  controller: _notes,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Record receipt')),
      ],
    );
  }
}

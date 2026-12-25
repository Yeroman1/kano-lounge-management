import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/idempotency_key.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'inventory_ui_helpers.dart';

class InventoryMovementsScreen extends ConsumerStatefulWidget {
  const InventoryMovementsScreen({super.key});

  @override
  ConsumerState<InventoryMovementsScreen> createState() =>
      _InventoryMovementsScreenState();
}

class _InventoryMovementsScreenState
    extends ConsumerState<InventoryMovementsScreen> {
  String _itemType = 'all';
  String _movementType = 'all';

  InventoryMovementQuery get _query => InventoryMovementQuery(
    itemType: _itemType == 'all' ? null : _itemType,
    movementType: _movementType == 'all' ? null : _movementType,
    limit: 100,
  );

  @override
  Widget build(BuildContext context) {
    final movements = ref.watch(inventoryMovementsProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock movements'),
        leading: IconButton(
          tooltip: 'Back to inventory',
          onPressed: () => context.go('/admin/inventory'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventoryMovementsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventoryMovementsProvider);
          await ref.read(inventoryMovementsProvider(_query).future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _itemType,
                    decoration: const InputDecoration(labelText: 'Item type'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All items')),
                      DropdownMenuItem(
                        value: 'ingredient',
                        child: Text('Ingredients'),
                      ),
                      DropdownMenuItem(
                        value: 'product',
                        child: Text('Finished products'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _itemType = value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _movementType,
                    decoration: const InputDecoration(labelText: 'Movement'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All types')),
                      DropdownMenuItem(
                        value: 'purchase_in',
                        child: Text('Purchase in'),
                      ),
                      DropdownMenuItem(
                        value: 'production_in',
                        child: Text('Production in'),
                      ),
                      DropdownMenuItem(
                        value: 'ingredient_consume',
                        child: Text('Ingredient consumed'),
                      ),
                      DropdownMenuItem(
                        value: 'sale_issue',
                        child: Text('Sale issue'),
                      ),
                      DropdownMenuItem(value: 'wastage', child: Text('Wastage')),
                      DropdownMenuItem(
                        value: 'adjustment',
                        child: Text('Adjustment'),
                      ),
                      DropdownMenuItem(
                        value: 'reversal',
                        child: Text('Reversal'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _movementType = value);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            movements.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventoryMovementsProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const InventoryEmptyCard(
                    icon: Icons.swap_vert,
                    title: 'No stock movements found',
                    message: 'Adjust the filters or record a receipt first.',
                  );
                }
                return Card(
                  child: Column(
                    children: [
                      for (final movement in rows)
                        StockMovementTile(
                          movement: movement,
                          onReverse: movement.isReversible
                              ? () => _reverse(movement)
                              : null,
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reverse(StockMovement movement) async {
    final draft = await showDialog<_ReverseDraft>(
      context: context,
      builder: (context) => _ReverseDialog(movement: movement),
    );
    if (draft == null || !mounted) {
      return;
    }
    try {
      final result = await ref
          .read(inventoryRepositoryProvider)
          .reverseMovement(
            movement.id,
            reason: draft.reason,
            idempotencyKey: draft.idempotencyKey,
          );
      if (!mounted) {
        return;
      }
      invalidateInventoryData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.replayed
                ? 'Reversal already recorded; no duplicate stock change was applied.'
                : 'Movement reversed. New balance: '
                      '${trimInventoryNumber(result.quantityOnHand)}.',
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

class _ReverseDraft {
  const _ReverseDraft({required this.reason, required this.idempotencyKey});

  final String reason;
  final String idempotencyKey;
}

class _ReverseDialog extends StatefulWidget {
  const _ReverseDialog({required this.movement});

  final StockMovement movement;

  @override
  State<_ReverseDialog> createState() => _ReverseDialogState();
}

class _ReverseDialogState extends State<_ReverseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = newIdempotencyKey('reversal');
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final movement = widget.movement;
    return AlertDialog(
      title: const Text('Reverse stock movement'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${movement.typeLabel} • ${movement.itemName} • '
              '${trimInventoryNumber(movement.quantityDelta)} '
              '${movement.unitOfMeasure ?? ''}',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Reason (required)'),
              maxLines: 2,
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
              _ReverseDraft(
                reason: _reason.text.trim(),
                idempotencyKey: _idempotencyKey,
              ),
            );
          },
          child: const Text('Reverse movement'),
        ),
      ],
    );
  }
}

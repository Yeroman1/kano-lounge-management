import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/idempotency_key.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/domain/auth_failures.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';

class FinishedStockScreen extends ConsumerWidget {
  const FinishedStockScreen({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stock = ref.watch(productStockProvider);
    final isAdmin = role == AppRole.admin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bakery finished stock'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go(role.dashboardPath),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(productStockProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(productStockProvider);
          await ref.read(productStockProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            stock.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, size: 36),
                      const SizedBox(height: 12),
                      Text(_friendlyError(error), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(productStockProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No tracked bakery products yet. Track finished stock '
                        'from the menu product editor first.',
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final item in rows) ...[
                      _StockCard(
                        stock: item,
                        isAdmin: isAdmin,
                        onAdjust: () => _adjust(context, ref, item),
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

  Future<void> _adjust(
    BuildContext context,
    WidgetRef ref,
    ProductStock stock,
  ) async {
    final values = await showDialog<_StockAdjustment>(
      context: context,
      builder: (context) => _StockAdjustmentDialog(stock: stock),
    );
    if (values == null || !context.mounted) {
      return;
    }

    try {
      await ref
          .read(inventoryRepositoryProvider)
          .adjustProductStockDetailed(
            stock.productId,
            StockAdjustmentInput(
              mode: values.mode,
              type: values.type,
              quantity: values.quantity,
              reason: values.reason,
              idempotencyKey: values.idempotencyKey,
            ),
          );
      if (!context.mounted) {
        return;
      }
      invalidateInventoryData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            values.type == AdjustmentType.wastage
                ? '${stock.name} wastage recorded.'
                : '${stock.name} stock adjusted.',
          ),
        ),
      );
    } catch (error) {
      if (error is SessionExpiredFailure) {
        ref.read(authControllerProvider.notifier).signOut();
        return;
      }
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard({
    required this.stock,
    required this.isAdmin,
    required this.onAdjust,
  });

  final ProductStock stock;
  final bool isAdmin;
  final VoidCallback onAdjust;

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
                  child: Text(stock.name, style: theme.textTheme.titleMedium),
                ),
                if (isAdmin)
                  IconButton(
                    tooltip: 'Adjust finished stock',
                    onPressed: onAdjust,
                    icon: const Icon(Icons.tune),
                  ),
              ],
            ),
            Text(
              stock.categoryName ?? 'Bakery',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Chip(
                  avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                  label: Text('${stock.stockLabel} on hand'),
                ),
                if (stock.isLowStock)
                  Chip(
                    backgroundColor: colors.errorContainer,
                    label: Text(
                      'Low stock',
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ),
                if (!stock.isActive)
                  const Chip(label: Text('Product inactive')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StockAdjustmentDialog extends StatefulWidget {
  const _StockAdjustmentDialog({required this.stock});

  final ProductStock stock;

  @override
  State<_StockAdjustmentDialog> createState() => _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState extends State<_StockAdjustmentDialog> {
  late final TextEditingController _quantity;
  final _reason = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late final String _idempotencyKey;
  AdjustmentMode _mode = AdjustmentMode.set;
  AdjustmentType _type = AdjustmentType.adjustment;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = newIdempotencyKey('product-stock');
    _quantity = TextEditingController(text: _trim(widget.stock.quantityOnHand));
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
      title: Text('Adjust ${widget.stock.name}'),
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
                    ? 'New quantity (${widget.stock.unitOfMeasure})'
                    : _type == AdjustmentType.wastage
                    ? 'Wasted quantity (${widget.stock.unitOfMeasure})'
                    : 'Quantity change (${widget.stock.unitOfMeasure})',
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
              _StockAdjustment(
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

class _StockAdjustment {
  const _StockAdjustment({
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

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

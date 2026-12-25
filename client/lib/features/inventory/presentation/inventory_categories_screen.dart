import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'inventory_ui_helpers.dart';

class InventoryCategoriesScreen extends ConsumerStatefulWidget {
  const InventoryCategoriesScreen({super.key});

  @override
  ConsumerState<InventoryCategoriesScreen> createState() =>
      _InventoryCategoriesScreenState();
}

class _InventoryCategoriesScreenState
    extends ConsumerState<InventoryCategoriesScreen> {
  String _scope = 'all';
  String _status = 'all';
  String? _busyId;

  IngredientScope? get _selectedScope {
    return switch (_scope) {
      'bakery' => IngredientScope.bakery,
      'drinks' => IngredientScope.drinks,
      'shared' => IngredientScope.shared,
      _ => null,
    };
  }

  bool? get _selectedStatus {
    return switch (_status) {
      'active' => true,
      'inactive' => false,
      _ => null,
    };
  }

  InventoryCategoryQuery get _query => InventoryCategoryQuery(
    scope: _selectedScope,
    isActive: _selectedStatus,
  );

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(inventoryCategoriesProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory categories'),
        leading: IconButton(
          tooltip: 'Back to inventory',
          onPressed: () => context.go('/admin/inventory'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventoryCategoriesProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventoryCategoriesProvider);
          await ref.read(inventoryCategoriesProvider(_query).future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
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
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All')),
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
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
            const SizedBox(height: 12),
            categories.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventoryCategoriesProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const InventoryEmptyCard(
                    icon: Icons.category_outlined,
                    title: 'No categories yet',
                    message:
                        'Create categories to group ingredients for bakery, drinks, or shared stock.',
                  );
                }
                return Column(
                  children: [
                    for (final category in rows) ...[
                      _CategoryCard(
                        category: category,
                        busy: _busyId == category.id,
                        onEdit: () => _openEditor(category: category),
                        onToggle: () => _toggleStatus(category),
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

  Future<void> _openEditor({InventoryCategory? category}) async {
    final input = await showDialog<InventoryCategoryInput>(
      context: context,
      builder: (context) => _CategoryEditorDialog(category: category),
    );
    if (input == null || !mounted) {
      return;
    }
    try {
      final repository = ref.read(inventoryRepositoryProvider);
      if (category == null) {
        await repository.createCategory(input);
      } else {
        await repository.updateCategory(category.id, input);
      }
      if (!mounted) {
        return;
      }
      invalidateInventoryData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            category == null ? 'Category created.' : 'Category updated.',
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

  Future<void> _toggleStatus(InventoryCategory category) async {
    setState(() => _busyId = category.id);
    try {
      await ref
          .read(inventoryRepositoryProvider)
          .setCategoryStatus(category.id, !category.isActive);
      if (!mounted) {
        return;
      }
      invalidateInventoryData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            category.isActive ? 'Category deactivated.' : 'Category activated.',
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
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
      }
    }
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
  });

  final InventoryCategory category;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                    category.name,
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
                  PopupMenuButton<String>(
                    tooltip: 'Category actions',
                    onSelected: (action) {
                      if (action == 'edit') {
                        onEdit();
                      } else {
                        onToggle();
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit category'),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(
                          category.isActive ? 'Deactivate' : 'Activate',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            Text(
              '${category.departmentScope.label} • ${category.itemCount} items'
              '${category.description == null || category.description!.isEmpty ? '' : ' • ${category.description}'}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                Chip(label: Text('Sort ${category.sortOrder}')),
                Chip(
                  label: Text(category.isActive ? 'Active' : 'Inactive'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({this.category});

  final InventoryCategory? category;

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _sortOrder;
  late IngredientScope _scope;
  late bool _isActive;

  @override
  void initState() {
    super.initState();
    final category = widget.category;
    _name = TextEditingController(text: category?.name ?? '');
    _description = TextEditingController(text: category?.description ?? '');
    _sortOrder = TextEditingController(text: '${category?.sortOrder ?? 0}');
    _scope = category?.departmentScope ?? IngredientScope.bakery;
    _isActive = category?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    Navigator.of(context).pop(
      InventoryCategoryInput(
        name: _name.text.trim(),
        departmentScope: _scope,
        description: _description.text.trim().isEmpty
            ? null
            : _description.text.trim(),
        sortOrder: int.parse(_sortOrder.text.trim()),
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.category != null;
    return AlertDialog(
      title: Text(editing ? 'Edit category' : 'Add category'),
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
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _sortOrder,
                decoration: const InputDecoration(labelText: 'Sort order'),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final parsed = int.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed < 0) {
                    return 'Enter a whole number of 0 or more.';
                  }
                  return null;
                },
              ),
              if (!editing)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../application/menu_providers.dart';
import '../domain/menu_models.dart';
import 'widgets/confirm_action_dialog.dart';
import 'widgets/menu_states.dart';

class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() =>
      _CategoryManagementScreenState();
}

class _CategoryManagementScreenState
    extends ConsumerState<CategoryManagementScreen> {
  String? _busyCategoryId;

  Future<void> _openDialog({MenuCategory? category}) async {
    final input = await showDialog<MenuCategoryInput>(
      context: context,
      builder: (_) => _CategoryDialog(category: category),
    );

    if (input == null || !mounted) {
      return;
    }

    try {
      final repository = ref.read(menuRepositoryProvider);
      if (category == null) {
        await repository.createCategory(input);
      } else {
        await repository.updateCategory(category.id, input);
      }
      if (!mounted) {
        return;
      }
      ref.invalidate(menuCategoriesProvider);
      ref.invalidate(menuProductsProvider);
      _showMessage(
        category == null ? 'Category created.' : 'Category updated.',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _handleError(error);
    }
  }

  Future<void> _toggleStatus(MenuCategory category) async {
    if (category.isActive) {
      final confirmed = await showMenuConfirmDialog(
        context,
        title: 'Deactivate category?',
        message:
            '${category.name} will be hidden from operational menus. It cannot be deactivated while it still has active products.',
        confirmLabel: 'Deactivate',
        destructive: true,
      );
      if (!confirmed || !mounted) {
        return;
      }
    }

    setState(() => _busyCategoryId = category.id);
    try {
      await ref
          .read(menuRepositoryProvider)
          .setCategoryStatus(category.id, !category.isActive);
      if (!mounted) {
        return;
      }
      ref.invalidate(menuCategoriesProvider);
      ref.invalidate(menuProductsProvider);
      _showMessage(
        category.isActive ? 'Category deactivated.' : 'Category activated.',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _busyCategoryId = null);
      }
    }
  }

  void _handleError(Object error) {
    _showMessage(friendlyMenuError(error));
    if (menuErrorRequiresSignOut(error)) {
      ref.read(authControllerProvider.notifier).signOut();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(menuCategoriesProvider(null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Product categories'),
        leading: IconButton(
          tooltip: 'Back to menu',
          onPressed: () => context.go('/admin/menu'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(menuCategoriesProvider),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Add category',
            onPressed: () => _openDialog(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: categories.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => MenuErrorState(
          message: friendlyMenuError(error),
          onRetry: () => ref.invalidate(menuCategoriesProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: MenuEmptyState(
                  title: 'No categories yet',
                  message:
                      'Create a bakery or drinks category before adding products.',
                  action: FilledButton.icon(
                    onPressed: () => _openDialog(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add category'),
                  ),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final category = items[index];
              return _CategoryCard(
                category: category,
                busy: _busyCategoryId == category.id,
                onEdit: () => _openDialog(category: category),
                onToggleStatus: () => _toggleStatus(category),
              );
            },
          );
        },
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.busy,
    required this.onEdit,
    required this.onToggleStatus,
  });

  final MenuCategory category;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: ListTile(
        onTap: busy ? null : onEdit,
        title: Row(
          children: [
            Expanded(child: Text(category.name)),
            MenuTag(
              label: category.department.label,
              background: colorScheme.secondaryContainer,
              foreground: colorScheme.onSecondaryContainer,
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (category.description != null &&
                  category.description!.isNotEmpty) ...[
                Text(category.description!),
                const SizedBox(height: 4),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Sort ${category.sortOrder}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (category.productCount != null)
                    Text(
                      '${category.productCount} products',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  MenuTag(
                    label: category.isActive ? 'Active' : 'Inactive',
                    background: category.isActive
                        ? colorScheme.tertiaryContainer
                        : colorScheme.errorContainer,
                    foreground: category.isActive
                        ? colorScheme.onTertiaryContainer
                        : colorScheme.onErrorContainer,
                  ),
                ],
              ),
            ],
          ),
        ),
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Switch.adaptive(
                value: category.isActive,
                onChanged: (_) => onToggleStatus(),
              ),
      ),
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.category});

  final MenuCategory? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _sortOrderController;
  late MenuDepartment _department;

  @override
  void initState() {
    super.initState();
    final category = widget.category;
    _nameController = TextEditingController(text: category?.name ?? '');
    _descriptionController = TextEditingController(
      text: category?.description ?? '',
    );
    _sortOrderController = TextEditingController(
      text: '${category?.sortOrder ?? 0}',
    );
    _department = category?.department ?? MenuDepartment.bakery;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _sortOrderController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    Navigator.of(context).pop(
      MenuCategoryInput(
        name: _nameController.text.trim(),
        department: _department,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        sortOrder: int.tryParse(_sortOrderController.text.trim()) ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.category == null ? 'Add category' : 'Edit category'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter a category name.'
                      : null,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<MenuDepartment>(
                  initialValue: _department,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: MenuDepartment.values
                      .map(
                        (department) => DropdownMenuItem(
                          value: department,
                          child: Text(department.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _department = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _sortOrderController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Sort order',
                    helperText: 'Lower numbers appear first.',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed < 0) {
                      return 'Enter a whole number of 0 or more.';
                    }
                    return null;
                  },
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
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

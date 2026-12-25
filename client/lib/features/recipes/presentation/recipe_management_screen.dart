import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/domain/auth_failures.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/inventory_models.dart';
import '../../menu/application/menu_providers.dart';
import '../../menu/domain/menu_models.dart';
import '../application/recipe_providers.dart';
import '../domain/recipe_models.dart';

class RecipeManagementScreen extends ConsumerStatefulWidget {
  const RecipeManagementScreen({super.key});

  @override
  ConsumerState<RecipeManagementScreen> createState() =>
      _RecipeManagementScreenState();
}

class _RecipeManagementScreenState
    extends ConsumerState<RecipeManagementScreen> {
  MenuDepartment _department = MenuDepartment.bakery;

  MenuProductQuery get _query => MenuProductQuery(
    department: _department,
    isActive: true,
    pageSize: 100,
    sortBy: 'name',
    sortDir: 'asc',
  );

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final products = ref.watch(menuProductsProvider(query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recipe management'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go('/admin'),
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
        onRefresh: () async {
          ref.invalidate(menuProductsProvider);
          ref.invalidate(productRecipeProvider);
          await ref.read(menuProductsProvider(query).future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<MenuDepartment>(
              segments: const [
                ButtonSegment(
                  value: MenuDepartment.bakery,
                  label: Text('Bakery'),
                  icon: Icon(Icons.bakery_dining_outlined),
                ),
                ButtonSegment(
                  value: MenuDepartment.drinks,
                  label: Text('Drinks'),
                  icon: Icon(Icons.local_cafe_outlined),
                ),
              ],
              selected: {_department},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _department = selection.first);
                }
              },
            ),
            const SizedBox(height: 12),
            products.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _ErrorCard(
                message: _friendlyError(error),
                onRetry: () => ref.invalidate(menuProductsProvider),
              ),
              data: (page) {
                if (page.products.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No active ${_department.label.toLowerCase()} products '
                        'yet. Add products from Menu management before '
                        'defining recipes.',
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final product in page.products) ...[
                      _RecipeProductCard(
                        product: product,
                        department: _department,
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

class _RecipeProductCard extends ConsumerWidget {
  const _RecipeProductCard({
    required this.product,
    required this.department,
  });

  final MenuProduct product;
  final MenuDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipe = ref.watch(productRecipeProvider(product.id));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: recipe.when(
          loading: () => const Row(
            children: [
              Expanded(child: Text('Loading recipe...')),
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(_friendlyError(error)),
            ],
          ),
          data: (data) {
            final active = data?.activeVersion;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (product.trackFinishedStock)
                      const Chip(label: Text('Tracked')),
                  ],
                ),
                const SizedBox(height: 4),
                if (data == null)
                  Text(
                    'No recipe defined.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  Text(
                    active == null
                        ? '${data.name} • no active version'
                        : '${data.name} • v${active.versionNumber} active',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (active != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final item in active.items)
                        Chip(
                          label: Text(
                            '${item.ingredientName} • ${item.quantityLabel}',
                          ),
                        ),
                    ],
                  ),
                ],
                const Divider(height: 20),
                if (data == null)
                  FilledButton.icon(
                    onPressed: () => _createRecipe(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Create recipe'),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Versions are versioned and immutable once active.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          showDragHandle: true,
                          builder: (context) => _RecipeSheet(
                            recipe: data,
                            department: department,
                          ),
                        ),
                        icon: const Icon(Icons.tune),
                        label: const Text('Manage'),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _createRecipe(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(recipeRepositoryProvider)
          .createRecipe(productId: product.id);
      if (!context.mounted) {
        return;
      }
      ref.invalidate(productRecipeProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Recipe created for ${product.name}.')),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }
}

class _RecipeSheet extends ConsumerWidget {
  const _RecipeSheet({required this.recipe, required this.department});

  final Recipe recipe;
  final MenuDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versions = ref.watch(recipeVersionsProvider(recipe.id));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(recipe.name, style: Theme.of(context).textTheme.titleLarge),
            Text(
              recipe.productName,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Flexible(
              child: versions.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_friendlyError(error)),
                ),
                data: (rows) {
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final version in rows) ...[
                        _VersionTile(
                          recipe: recipe,
                          version: version,
                          department: department,
                        ),
                        const Divider(height: 1),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            _openEditor(context, ref, version: null),
                        icon: const Icon(Icons.add),
                        label: const Text('New version'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    required RecipeVersion? version,
  }) async {
    final ingredients = await ref.read(
      ingredientsProvider(const IngredientQuery(isActive: true)).future,
    );
    if (!context.mounted) {
      return;
    }

    final usable = _ingredientsForDepartment(ingredients, department);
    if (usable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            department == MenuDepartment.drinks
                ? 'Add active drinks or shared ingredients first.'
                : 'Add active bakery or shared ingredients first.',
          ),
        ),
      );
      return;
    }

    final request = await showDialog<_VersionDraft>(
      context: context,
      builder: (context) =>
          _VersionEditorDialog(ingredients: usable, version: version),
    );
    if (request == null || !context.mounted) {
      return;
    }

    try {
      final repository = ref.read(recipeRepositoryProvider);
      if (version == null) {
        await repository.createVersion(
          recipeId: recipe.id,
          items: request.items,
          notes: request.notes,
        );
      } else {
        await repository.updateVersion(
          versionId: version.id,
          items: request.items,
          notes: request.notes,
        );
      }
      if (!context.mounted) {
        return;
      }
      ref.invalidate(recipeVersionsProvider);
      ref.invalidate(productRecipeProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            version == null ? 'Version created.' : 'Version updated.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }
}

class _VersionTile extends ConsumerWidget {
  const _VersionTile({
    required this.recipe,
    required this.version,
    required this.department,
  });

  final Recipe recipe;
  final RecipeVersion version;
  final MenuDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Version ${version.versionNumber}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Chip(label: Text(version.status.label)),
              if (version.status != RecipeVersionStatus.active)
                TextButton(
                  onPressed: () => _activate(context, ref),
                  child: const Text('Activate'),
                ),
              if (version.status == RecipeVersionStatus.draft)
                IconButton(
                  tooltip: 'Edit draft',
                  onPressed: () => _edit(context, ref),
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          if (version.items.isEmpty)
            Text('No ingredients.', style: theme.textTheme.bodySmall)
          else
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final item in version.items)
                  Chip(
                    label: Text(
                      '${item.ingredientName} • ${item.quantityLabel}',
                    ),
                  ),
              ],
            ),
          if (version.notes != null && version.notes!.isNotEmpty)
            Text(version.notes!, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Future<void> _activate(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(recipeRepositoryProvider).activateVersion(version.id);
      if (!context.mounted) {
        return;
      }
      ref.invalidate(recipeVersionsProvider);
      ref.invalidate(productRecipeProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Version ${version.versionNumber} activated.')),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final ingredients = await ref.read(
      ingredientsProvider(const IngredientQuery(isActive: true)).future,
    );
    if (!context.mounted) {
      return;
    }

    final usable = _ingredientsForDepartment(ingredients, department);
    final draft = await showDialog<_VersionDraft>(
      context: context,
      builder: (context) =>
          _VersionEditorDialog(ingredients: usable, version: version),
    );
    if (draft == null || !context.mounted) {
      return;
    }

    try {
      await ref
          .read(recipeRepositoryProvider)
          .updateVersion(
            versionId: version.id,
            items: draft.items,
            notes: draft.notes,
          );
      if (!context.mounted) {
        return;
      }
      ref.invalidate(recipeVersionsProvider);
      ref.invalidate(productRecipeProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Draft version updated.')));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }
}

class _VersionEditorDialog extends StatefulWidget {
  const _VersionEditorDialog({required this.ingredients, this.version});

  final List<Ingredient> ingredients;
  final RecipeVersion? version;

  @override
  State<_VersionEditorDialog> createState() => _VersionEditorDialogState();
}

class _VersionEditorDialogState extends State<_VersionEditorDialog> {
  final _notes = TextEditingController();
  final Map<String, TextEditingController> _quantities = {};
  final Map<String, bool> _selected = {};

  @override
  void initState() {
    super.initState();
    _notes.text = widget.version?.notes ?? '';
    final existing = <String, double>{
      for (final item in widget.version?.items ?? const <RecipeItem>[])
        item.ingredientId: item.quantity,
    };
    for (final ingredient in widget.ingredients) {
      final quantity = existing[ingredient.id];
      _selected[ingredient.id] = quantity != null;
      _quantities[ingredient.id] = TextEditingController(
        text: quantity == null ? '' : _trim(quantity),
      );
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final items = <RecipeItemInput>[];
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
        RecipeItemInput(ingredientId: ingredient.id, quantity: quantity),
      );
    }
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one ingredient.')),
      );
      return;
    }

    Navigator.of(context).pop(
      _VersionDraft(
        items: items,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.version == null
            ? 'New recipe version'
            : 'Edit version ${widget.version!.versionNumber}',
      ),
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
                    '${ingredient.departmentScope.label} • ${ingredient.unitOfMeasure}',
                  ),
                  onChanged: (value) {
                    setState(() => _selected[ingredient.id] = value == true);
                  },
                ),
                if (_selected[ingredient.id] == true)
                  TextField(
                    controller: _quantities[ingredient.id],
                    decoration: InputDecoration(
                      labelText: 'Quantity (${ingredient.unitOfMeasure})',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                const Divider(height: 16),
              ],
              TextField(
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

List<Ingredient> _ingredientsForDepartment(
  List<Ingredient> ingredients,
  MenuDepartment department,
) {
  return ingredients
      .where(
        (item) => department == MenuDepartment.bakery
            ? item.departmentScope != IngredientScope.drinks
            : item.departmentScope != IngredientScope.bakery,
      )
      .toList(growable: false);
}

class _VersionDraft {
  const _VersionDraft({required this.items, this.notes});

  final List<RecipeItemInput> items;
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

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

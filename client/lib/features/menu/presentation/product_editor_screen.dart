import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/application/auth_providers.dart';
import '../application/menu_providers.dart';
import '../domain/menu_models.dart';
import 'widgets/confirm_action_dialog.dart';
import 'widgets/menu_states.dart';

class ProductEditorScreen extends ConsumerWidget {
  const ProductEditorScreen({super.key, this.productId});

  final String? productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = productId;
    if (id == null) {
      return const _ProductForm();
    }

    final product = ref.watch(menuProductProvider(id));
    return product.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Edit product')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Edit product')),
        body: MenuErrorState(
          message: friendlyMenuError(error),
          onRetry: () => ref.invalidate(menuProductProvider(id)),
        ),
      ),
      data: (value) => _ProductForm(product: value),
    );
  }
}

class _ProductForm extends ConsumerStatefulWidget {
  const _ProductForm({this.product});

  final MenuProduct? product;

  @override
  ConsumerState<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<_ProductForm> {
  static const _imageLimitBytes = 5 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _skuController;
  late final TextEditingController _priceController;
  late final TextEditingController _unitController;
  late final TextEditingController _thresholdController;

  String? _categoryId;
  bool _trackFinishedStock = false;
  bool _isAvailable = true;
  bool _saving = false;
  bool _removeImage = false;
  Uint8List? _imageBytes;
  String? _imageContentType;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.name ?? '');
    _descriptionController = TextEditingController(
      text: product?.description ?? '',
    );
    _skuController = TextEditingController(text: product?.sku ?? '');
    _priceController = TextEditingController(
      text: product == null ? '' : product.unitPrice.toStringAsFixed(2),
    );
    _unitController = TextEditingController(
      text: product?.unitOfMeasure ?? 'unit',
    );
    _thresholdController = TextEditingController(
      text: product == null
          ? '0'
          : product.lowStockThreshold.toStringAsFixed(
              product.lowStockThreshold % 1 == 0 ? 0 : 3,
            ),
    );
    _categoryId = product?.category?.id;
    _trackFinishedStock = product?.trackFinishedStock ?? false;
    _isAvailable = product?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _skuController.dispose();
    _priceController.dispose();
    _unitController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (picked == null) {
        return;
      }

      final bytes = await picked.readAsBytes();
      if (bytes.length > _imageLimitBytes) {
        _showMessage('Product images must be 5 MB or smaller.');
        return;
      }

      final contentType = _contentTypeFor(picked);
      if (contentType == null) {
        _showMessage('Choose a JPEG, PNG, or WebP image.');
        return;
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _imageBytes = bytes;
        _imageContentType = contentType;
        _removeImage = false;
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Could not read the selected image.');
      }
    }
  }

  Future<void> _clearImage() async {
    final hasSavedImage = widget.product?.imageUrl != null && !_removeImage;
    if (hasSavedImage) {
      final confirmed = await showMenuConfirmDialog(
        context,
        title: 'Remove product image?',
        message:
            'The image will be removed when you save. The product itself is not deleted.',
        confirmLabel: 'Remove image',
        destructive: true,
      );
      if (!confirmed || !mounted) {
        return;
      }
    }

    setState(() {
      _imageBytes = null;
      _imageContentType = null;
      _removeImage = widget.product?.imageUrl != null;
    });
  }

  MenuCategory? _selectedCategory(List<MenuCategory> items) {
    final categoryId = _categoryId;
    if (categoryId == null) {
      return null;
    }
    for (final category in items) {
      if (category.id == categoryId) {
        return category;
      }
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final categoryId = _categoryId;
    final price = double.tryParse(_priceController.text.trim());
    if (categoryId == null || price == null) {
      _showMessage('Select a category and enter a valid price.');
      return;
    }

    final input = MenuProductInput(
      name: _nameController.text.trim(),
      categoryId: categoryId,
      unitPrice: price,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      sku: _skuController.text.trim().isEmpty
          ? null
          : _skuController.text.trim(),
      unitOfMeasure: _unitController.text.trim(),
      trackFinishedStock: _trackFinishedStock,
      lowStockThreshold: double.tryParse(_thresholdController.text.trim()) ?? 0,
      isAvailable: _isAvailable,
    );

    setState(() => _saving = true);
    try {
      final repository = ref.read(menuRepositoryProvider);
      var saved = _isEditing
          ? await repository.updateProduct(widget.product!.id, input)
          : await repository.createProduct(input);

      if (_imageBytes != null && _imageContentType != null) {
        saved = await repository.uploadImage(
          saved.id,
          _imageBytes!,
          _imageContentType!,
        );
      } else if (_isEditing && _removeImage) {
        saved = await repository.removeImage(saved.id);
      }

      if (!mounted) {
        return;
      }

      ref.invalidate(menuProductsProvider);
      ref.invalidate(menuCategoriesProvider);
      ref.invalidate(menuProductProvider);
      ref.invalidate(productHistoryProvider);
      _showMessage(_isEditing ? 'Product updated.' : 'Product created.');
      context.go('/admin/menu');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessage(friendlyMenuError(error));
      if (menuErrorRequiresSignOut(error)) {
        ref.read(authControllerProvider.notifier).signOut();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  String? _contentTypeFor(XFile file) {
    final mime = file.mimeType?.toLowerCase();
    if (mime == 'image/jpeg' || mime == 'image/jpg') {
      return 'image/jpeg';
    }
    if (mime == 'image/png') {
      return 'image/png';
    }
    if (mime == 'image/webp') {
      return 'image/webp';
    }

    final name = file.name.toLowerCase();
    if (name.endsWith('.jpg') || name.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (name.endsWith('.png')) {
      return 'image/png';
    }
    if (name.endsWith('.webp')) {
      return 'image/webp';
    }
    return null;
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
    final categories = ref.watch(menuCategoriesProvider(null));

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit product' : 'Add product'),
        leading: IconButton(
          tooltip: 'Back to menu',
          onPressed: () => context.go('/admin/menu'),
          icon: const Icon(Icons.arrow_back),
        ),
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
                  title: 'Create a category first',
                  message:
                      'Every product belongs to one bakery or drinks category.',
                  action: FilledButton.icon(
                    onPressed: () => context.go('/admin/menu/categories'),
                    icon: const Icon(Icons.category_outlined),
                    label: const Text('Manage categories'),
                  ),
                ),
              ),
            );
          }

          final selectedCategory = _selectedCategory(items);

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                _buildImageCard(context),
                if (_isEditing) ...[
                  const SizedBox(height: 16),
                  _buildDetailsCard(context),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  maxLength: 150,
                  decoration: const InputDecoration(labelText: 'Product name'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter a product name.'
                      : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: items.map((category) {
                    final selected = category.id == _categoryId;
                    return DropdownMenuItem(
                      value: category.id,
                      enabled: category.isActive || selected,
                      child: Text(
                        category.isActive
                            ? category.name
                            : '${category.name} (inactive)',
                      ),
                    );
                  }).toList(),
                  onChanged: (value) => setState(() => _categoryId = value),
                  validator: (value) =>
                      value == null ? 'Select a category.' : null,
                ),
                if (selectedCategory != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 4),
                    child: Text(
                      'Operational department: ${selectedCategory.department.label}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _skuController,
                  maxLength: 64,
                  decoration: const InputDecoration(
                    labelText: 'SKU (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Unit price (ETB)',
                        ),
                        validator: _priceValidator,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _unitController,
                        maxLength: 32,
                        decoration: const InputDecoration(labelText: 'Unit'),
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? 'Enter a unit.'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _thresholdController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Low-stock threshold',
                    helperText:
                        'Used by later inventory phases when stock tracking is enabled.',
                  ),
                  validator: _thresholdValidator,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Track finished stock'),
                  subtitle: const Text(
                    'Reserve this product for finished-goods inventory tracking.',
                  ),
                  value: _trackFinishedStock,
                  onChanged: (value) =>
                      setState(() => _trackFinishedStock = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available to order'),
                  subtitle: const Text(
                    'Waiters only see active products that are marked available.',
                  ),
                  value: _isAvailable,
                  onChanged: (value) => setState(() => _isAvailable = value),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_isEditing ? 'Save changes' : 'Create product'),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 24),
                  ProductHistorySection(productId: widget.product!.id),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildImageCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final imageUrl = widget.product?.imageUrl;
    final hasImage = _imageBytes != null || (imageUrl != null && !_removeImage);

    Widget preview;
    if (_imageBytes != null) {
      preview = Image.memory(
        _imageBytes!,
        width: 112,
        height: 112,
        fit: BoxFit.cover,
      );
    } else if (hasImage) {
      preview = Image.network(
        imageUrl!,
        width: 112,
        height: 112,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _imagePlaceholder(colorScheme),
      );
    } else {
      preview = _imagePlaceholder(colorScheme);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: preview),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Product image', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'JPEG, PNG, or WebP up to 5 MB. A clear, square photo works best.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _pickImage,
                        icon: const Icon(Icons.upload_outlined),
                        label: Text(hasImage ? 'Replace' : 'Choose image'),
                      ),
                      if (hasImage)
                        TextButton.icon(
                          onPressed: _saving ? null : _clearImage,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Remove'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsCard(BuildContext context) {
    final product = widget.product!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final category = product.category;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline, size: 20),
                const SizedBox(width: 8),
                Text('Product details', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            _detailRow(context, 'Product ID', product.id, selectable: true),
            _detailRow(
              context,
              'Category',
              category == null
                  ? 'No category'
                  : '${category.name} • ${category.department.label}',
            ),
            _detailRow(
              context,
              'Status',
              '${product.isActive ? 'Active' : 'Inactive'} • '
                  '${product.isAvailable ? 'Available' : 'Unavailable'}',
            ),
            _detailRow(
              context,
              'Created',
              product.createdAt == null
                  ? 'Not recorded'
                  : _formatTimestamp(product.createdAt!),
            ),
            _detailRow(
              context,
              'Updated',
              product.updatedAt == null
                  ? 'Not recorded'
                  : _formatTimestamp(product.updatedAt!),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Price changes never rewrite historical order snapshots.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(
    BuildContext context,
    String label,
    String value, {
    bool selectable = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: selectable
                ? SelectableText(value, style: theme.textTheme.bodyMedium)
                : Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }

  Widget _imagePlaceholder(ColorScheme colorScheme) {
    return Container(
      width: 112,
      height: 112,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.local_dining_outlined,
        size: 36,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  String? _priceValidator(String? value) {
    final text = value?.trim() ?? '';
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text)) {
      return 'Use a price with up to 2 decimals.';
    }
    final parsed = double.tryParse(text);
    if (parsed == null || parsed < 0) {
      return 'Enter a valid price.';
    }
    return null;
  }

  String? _thresholdValidator(String? value) {
    final text = value?.trim() ?? '';
    if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(text)) {
      return 'Use 0 or more with up to 3 decimals.';
    }
    return null;
  }
}

class ProductHistorySection extends ConsumerWidget {
  const ProductHistorySection({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(productHistoryProvider(productId));
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.history, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Product history',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh history',
                  onPressed: () => ref.invalidate(productHistoryProvider),
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            history.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  friendlyMenuError(error),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No recorded changes yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }

                return Column(
                  children: entries.take(10).map((entry) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.circle, size: 8),
                      title: Text(entry.actionLabel),
                      subtitle: Text(
                        [
                          if (entry.actorName != null) entry.actorName!,
                          if (entry.actorRole.isNotEmpty)
                            entry.actorRole.replaceAll('_', ' '),
                          if (entry.createdAt != null)
                            _formatTimestamp(entry.createdAt!),
                        ].join(' • '),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _formatTimestamp(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

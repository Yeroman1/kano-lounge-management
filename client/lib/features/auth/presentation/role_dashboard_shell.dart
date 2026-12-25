import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/auth_providers.dart';
import '../domain/app_role.dart';

/// Shared placeholder dashboard used to verify role-based routing.
class RoleDashboardShell extends ConsumerWidget {
  const RoleDashboardShell({
    super.key,
    required this.role,
    required this.title,
    required this.description,
  });

  final AppRole role;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final auth = ref.watch(authControllerProvider);
    final profile = auth.profile;

    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (role == AppRole.admin)
            IconButton(
              tooltip: 'Inventory dashboard',
              onPressed: () => context.go('/admin/inventory'),
              icon: const Icon(Icons.warehouse_outlined),
            ),
          if (role == AppRole.admin)
            IconButton(
              tooltip: 'Waiter accounts',
              onPressed: () => context.go('/admin/waiter-accounts'),
              icon: const Icon(Icons.account_balance_wallet_outlined),
            ),
          IconButton(
            tooltip: 'Refresh my role',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).refreshProfile(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                          child: Icon(_iconForRole(role)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                role.label,
                                style: theme.textTheme.titleLarge,
                              ),
                              Text(
                                description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 32),
                    _InfoRow(label: 'Signed in as', value: profile.fullName),
                    const SizedBox(height: 8),
                    _InfoRow(label: 'Email', value: profile.email),
                    const SizedBox(height: 8),
                    _InfoRow(label: 'Role', value: profile.role.label),
                    const SizedBox(height: 8),
                    _InfoRow(
                      label: 'Account status',
                      value: profile.isActive ? 'Active' : 'Deactivated',
                    ),
                    if (role == AppRole.admin) ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => context.go('/admin/employees'),
                          icon: const Icon(Icons.people_outline),
                          label: const Text('Manage employees'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: () => context.go(_menuPathFor(role)),
                        icon: const Icon(Icons.restaurant_menu),
                        label: Text(
                          role == AppRole.admin ? 'Manage menu' : 'View menu',
                        ),
                      ),
                    ),
                    if (role == AppRole.admin) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.go('/admin/ingredients'),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('Manage ingredients'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.go('/admin/recipes'),
                          icon: const Icon(Icons.menu_book_outlined),
                          label: const Text('Manage recipes'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.go('/admin/bakery-stock'),
                          icon: const Icon(Icons.bakery_dining_outlined),
                          label: const Text('Bakery finished stock'),
                        ),
                      ),
                    ],
                    if (role == AppRole.baker) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.go('/baker/production'),
                          icon: const Icon(Icons.bakery_dining_outlined),
                          label: const Text('Production batches'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.go('/baker/ingredients'),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('Ingredient stock'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Role-specific ordering, production, and reporting '
                        'workflows are implemented in later phases.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconForRole(AppRole role) => switch (role) {
    AppRole.admin => Icons.admin_panel_settings_outlined,
    AppRole.baker => Icons.bakery_dining_outlined,
    AppRole.bakeryCashier => Icons.storefront_outlined,
    AppRole.drinksCashier => Icons.local_cafe_outlined,
    AppRole.waiter => Icons.room_service_outlined,
  };

  String _menuPathFor(AppRole role) => switch (role) {
    AppRole.admin => '/admin/menu',
    AppRole.baker => '/baker/menu',
    AppRole.bakeryCashier => '/bakery-cashier/menu',
    AppRole.drinksCashier => '/drinks-cashier/menu',
    AppRole.waiter => '/waiter/menu',
  };
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}

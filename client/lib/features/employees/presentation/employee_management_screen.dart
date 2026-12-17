import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/domain/auth_failures.dart';
import '../../auth/domain/employee_profile.dart';
import '../application/employee_providers.dart';

class EmployeeManagementScreen extends ConsumerWidget {
  const EmployeeManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employees = ref.watch(employeesProvider);
    final currentUserId = ref.watch(authControllerProvider).profile?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Employee management'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go('/admin'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(employeesProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: employees.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: _friendlyError(error),
          onRetry: () => ref.invalidate(employeesProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const _EmptyState();
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final employee = items[index];
              return _EmployeeCard(
                employee: employee,
                isSelf: employee.id == currentUserId,
                onChangeRole: () => _changeRole(context, ref, employee),
                onToggleStatus: () => _toggleStatus(context, ref, employee),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _changeRole(
    BuildContext context,
    WidgetRef ref,
    EmployeeProfile employee,
  ) async {
    final role = await showDialog<AppRole>(
      context: context,
      builder: (_) => _RoleDialog(currentRole: employee.role),
    );

    if (role == null || role == employee.role || !context.mounted) {
      return;
    }

    try {
      await ref.read(employeeRepositoryProvider).updateRole(employee.id, role);
      if (!context.mounted) {
        return;
      }
      ref.invalidate(employeesProvider);
      _showMessage(context, 'Role updated.');
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      _handleError(context, ref, error);
    }
  }

  Future<void> _toggleStatus(
    BuildContext context,
    WidgetRef ref,
    EmployeeProfile employee,
  ) async {
    final nextStatus = !employee.isActive;

    try {
      await ref
          .read(employeeRepositoryProvider)
          .setStatus(employee.id, nextStatus);
      if (!context.mounted) {
        return;
      }
      ref.invalidate(employeesProvider);
      _showMessage(
        context,
        nextStatus ? 'Employee activated.' : 'Employee deactivated.',
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      _handleError(context, ref, error);
    }
  }
}

void _handleError(BuildContext context, WidgetRef ref, Object error) {
  final String? code = error is AuthFailure
      ? error.code
      : error is AppException
      ? error.code
      : null;

  final requiresSignOut =
      error is SessionExpiredFailure ||
      code == 'INVALID_TOKEN' ||
      code == 'ACCOUNT_INACTIVE' ||
      code == 'ACCOUNT_NOT_PROVISIONED';

  _showMessage(context, _friendlyError(error));
  if (requiresSignOut) {
    ref.read(authControllerProvider.notifier).signOut();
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

void _showMessage(BuildContext context, String message) {
  if (!context.mounted) {
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

enum _EmployeeAction { changeRole, toggleStatus }

class _EmployeeCard extends StatelessWidget {
  const _EmployeeCard({
    required this.employee,
    required this.isSelf,
    required this.onChangeRole,
    required this.onToggleStatus,
  });

  final EmployeeProfile employee;
  final bool isSelf;
  final VoidCallback onChangeRole;
  final VoidCallback onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          foregroundColor: colorScheme.onPrimaryContainer,
          child: Text(_initial(employee.fullName)),
        ),
        title: Text(employee.fullName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(employee.email),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _Tag(
                  label: employee.role.label,
                  background: colorScheme.secondaryContainer,
                  foreground: colorScheme.onSecondaryContainer,
                ),
                _Tag(
                  label: employee.isActive ? 'Active' : 'Deactivated',
                  background: employee.isActive
                      ? colorScheme.tertiaryContainer
                      : colorScheme.errorContainer,
                  foreground: employee.isActive
                      ? colorScheme.onTertiaryContainer
                      : colorScheme.onErrorContainer,
                ),
                if (isSelf)
                  _Tag(
                    label: 'You',
                    background: colorScheme.surfaceContainerHighest,
                    foreground: colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ],
        ),
        trailing: isSelf
            ? null
            : PopupMenuButton<_EmployeeAction>(
                tooltip: 'Employee actions',
                onSelected: (action) {
                  switch (action) {
                    case _EmployeeAction.changeRole:
                      onChangeRole();
                    case _EmployeeAction.toggleStatus:
                      onToggleStatus();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _EmployeeAction.changeRole,
                    child: Text('Change role'),
                  ),
                  PopupMenuItem(
                    value: _EmployeeAction.toggleStatus,
                    child: Text(employee.isActive ? 'Deactivate' : 'Activate'),
                  ),
                ],
              ),
      ),
    );
  }

  String _initial(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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

class _RoleDialog extends StatelessWidget {
  const _RoleDialog({required this.currentRole});

  final AppRole currentRole;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SimpleDialog(
      title: const Text('Change role'),
      children: AppRole.values.map((role) {
        final selected = role == currentRole;
        return SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(role),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(role.label)),
              if (selected)
                Text(
                  'Current',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'No employees yet. Accounts are provisioned by an administrator '
          'through the server-side tooling, then shown here after refresh.',
          textAlign: TextAlign.center,
        ),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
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

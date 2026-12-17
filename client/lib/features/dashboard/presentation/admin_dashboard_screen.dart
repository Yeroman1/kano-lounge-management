import 'package:flutter/material.dart';

import '../../auth/domain/app_role.dart';
import '../../auth/presentation/role_dashboard_shell.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleDashboardShell(
      role: AppRole.admin,
      title: 'Admin Dashboard',
      description:
          'Employee accounts, centralized menu, reporting, and oversight.',
    );
  }
}

import 'package:flutter/material.dart';

import '../../auth/domain/app_role.dart';
import '../../auth/presentation/role_dashboard_shell.dart';

class WaiterDashboardScreen extends StatelessWidget {
  const WaiterDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleDashboardShell(
      role: AppRole.waiter,
      title: 'Waiter Dashboard',
      description: 'Orders, tables, and customer service overview.',
    );
  }
}

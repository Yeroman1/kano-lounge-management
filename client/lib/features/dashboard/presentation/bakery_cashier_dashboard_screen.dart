import 'package:flutter/material.dart';

import '../../auth/domain/app_role.dart';
import '../../auth/presentation/role_dashboard_shell.dart';

class BakeryCashierDashboardScreen extends StatelessWidget {
  const BakeryCashierDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleDashboardShell(
      role: AppRole.bakeryCashier,
      title: 'Bakery Cashier Dashboard',
      description: 'Bakery counter sales and department fulfillment overview.',
    );
  }
}

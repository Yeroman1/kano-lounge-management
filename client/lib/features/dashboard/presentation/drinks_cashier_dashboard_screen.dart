import 'package:flutter/material.dart';

import '../../auth/domain/app_role.dart';
import '../../auth/presentation/role_dashboard_shell.dart';

class DrinksCashierDashboardScreen extends StatelessWidget {
  const DrinksCashierDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleDashboardShell(
      role: AppRole.drinksCashier,
      title: 'Drinks Cashier Dashboard',
      description: 'Drinks preparation and department fulfillment overview.',
    );
  }
}

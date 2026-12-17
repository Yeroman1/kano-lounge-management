import 'package:flutter/material.dart';

import '../../auth/domain/app_role.dart';
import '../../auth/presentation/role_dashboard_shell.dart';

class BakerDashboardScreen extends StatelessWidget {
  const BakerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleDashboardShell(
      role: AppRole.baker,
      title: 'Baker Dashboard',
      description: 'Production batches, ingredients, and bakery prep overview.',
    );
  }
}

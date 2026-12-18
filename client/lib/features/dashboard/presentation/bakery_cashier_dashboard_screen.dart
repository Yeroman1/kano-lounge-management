import 'package:flutter/material.dart';

import '../../cashier/presentation/cashier_dashboard_screen.dart';
import '../../orders/domain/order_models.dart';

class BakeryCashierDashboardScreen extends StatelessWidget {
  const BakeryCashierDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CashierDashboardScreen(department: OrderDepartment.bakery);
  }
}

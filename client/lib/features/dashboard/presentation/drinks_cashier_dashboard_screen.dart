import 'package:flutter/material.dart';

import '../../cashier/presentation/cashier_dashboard_screen.dart';
import '../../orders/domain/order_models.dart';

class DrinksCashierDashboardScreen extends StatelessWidget {
  const DrinksCashierDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CashierDashboardScreen(department: OrderDepartment.drinks);
  }
}

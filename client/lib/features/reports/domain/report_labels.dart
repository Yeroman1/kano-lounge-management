String formatDepartment(Object? value) {
  switch (value) {
    case 'bakery':
      return 'Bakery';
    case 'drinks':
      return 'Drinks';
    case null:
    case '':
      return 'All departments';
    default:
      return '$value';
  }
}

String formatOrderStatus(Object? value) {
  switch (value) {
    case 'open':
      return 'Open';
    case 'in_progress':
      return 'In progress';
    case 'ready':
      return 'Ready';
    case 'collected':
      return 'Collected';
    case 'served':
      return 'Served';
    case 'cancelled':
      return 'Cancelled';
    default:
      return value is String && value.isNotEmpty ? value : '—';
  }
}

String formatProductionStatus(Object? value) {
  switch (value) {
    case 'draft':
      return 'Draft';
    case 'in_progress':
      return 'In progress';
    case 'completed':
      return 'Completed';
    case 'cancelled':
      return 'Cancelled';
    case null:
    case '':
      return 'All statuses';
    default:
      return '$value';
  }
}

String formatEntryType(Object? value) {
  switch (value) {
    case 'debit_issuance':
      return 'Issued items (debit)';
    case 'credit_settlement':
      return 'Settlement payment (credit)';
    case 'adjustment_debit':
      return 'Debit adjustment';
    case 'adjustment_credit':
      return 'Credit adjustment';
    case 'reversal':
      return 'Reversal';
    case null:
    case '':
      return 'All entry types';
    default:
      return '$value';
  }
}

String formatMovementType(Object? value) {
  switch (value) {
    case 'purchase_in':
      return 'Purchase in';
    case 'production_in':
      return 'Production in';
    case 'ingredient_consume':
      return 'Ingredient consumption';
    case 'sale_issue':
      return 'Sale issue';
    case 'wastage':
      return 'Wastage';
    case 'adjustment':
      return 'Adjustment';
    case 'reversal':
      return 'Reversal';
    case null:
    case '':
      return 'All movement types';
    default:
      return '$value';
  }
}

String formatItemType(Object? value) {
  switch (value) {
    case 'ingredient':
      return 'Ingredient';
    case 'product':
      return 'Finished product';
    case null:
    case '':
      return 'All items';
    default:
      return '$value';
  }
}

String formatStockStatus(Object? value) {
  switch (value) {
    case 'low':
      return 'Low stock';
    case 'out':
      return 'Out of stock';
    case 'in':
      return 'In stock';
    case 'all':
    case null:
    case '':
      return 'All stock';
    default:
      return '$value';
  }
}

String formatCostSource(Object? value) {
  switch (value) {
    case 'average':
      return 'Average cost';
    case 'latest':
      return 'Latest receipt cost';
    case 'none':
    case null:
    case '':
      return 'No cost';
    default:
      return '$value';
  }
}

String formatRole(Object? value) {
  switch (value) {
    case 'admin':
      return 'Administrator';
    case 'baker':
      return 'Baker';
    case 'bakery_cashier':
      return 'Bakery cashier';
    case 'drinks_cashier':
      return 'Drinks cashier';
    case 'waiter':
      return 'Waiter';
    case null:
    case '':
      return '—';
    default:
      return '$value';
  }
}

String formatYesNo(bool? value) => value == true ? 'Yes' : 'No';

String formatSortOption(Object? value) {
  switch (value) {
    case null:
    case '':
      return 'Sales (high to low)';
    case 'sales_desc':
      return 'Sales (high to low)';
    case 'sales_asc':
      return 'Sales (low to high)';
    case 'quantity_desc':
      return 'Quantity (high to low)';
    case 'quantity_asc':
      return 'Quantity (low to high)';
    default:
      return '$value';
  }
}

String formatGranularity(Object? value) {
  switch (value) {
    case 'week':
      return 'Weekly';
    case 'month':
      return 'Monthly';
    case 'day':
    case null:
    case '':
      return 'Daily';
    default:
      return '$value';
  }
}

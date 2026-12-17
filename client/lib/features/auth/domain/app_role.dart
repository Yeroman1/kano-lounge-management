/// The five operational roles defined by the Phase 1 permissions matrix.
///
/// [wireValue] matches the database/API role domain exactly and must never be
/// trusted from client input; it is used for display and route mapping only.
enum AppRole {
  admin('admin', 'Administrator', '/admin'),
  baker('baker', 'Baker', '/baker'),
  bakeryCashier('bakery_cashier', 'Bakery Cashier', '/bakery-cashier'),
  drinksCashier('drinks_cashier', 'Drinks Cashier', '/drinks-cashier'),
  waiter('waiter', 'Waiter', '/waiter');

  const AppRole(this.wireValue, this.label, this.dashboardPath);

  final String wireValue;
  final String label;
  final String dashboardPath;

  static AppRole? fromWire(String? value) {
    for (final role in AppRole.values) {
      if (role.wireValue == value) {
        return role;
      }
    }
    return null;
  }
}

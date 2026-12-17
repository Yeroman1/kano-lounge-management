import '../../auth/domain/app_role.dart';
import '../../auth/domain/employee_profile.dart';

/// Admin-only employee management operations backed by the Express API.
///
/// Account creation is intentionally absent: credentials are provisioned by an
/// administrator through trusted server-side tooling, never from the app.
abstract class EmployeeRepository {
  bool get isConfigured;

  Future<List<EmployeeProfile>> list();

  Future<EmployeeProfile> updateRole(String id, AppRole role);

  Future<EmployeeProfile> setStatus(String id, bool isActive);
}

import '../../auth/domain/auth_failures.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/domain/employee_profile.dart';
import '../domain/employee_repository.dart';

class DisabledEmployeeRepository implements EmployeeRepository {
  const DisabledEmployeeRepository();

  @override
  bool get isConfigured => false;

  @override
  Future<List<EmployeeProfile>> list() async {
    throw const SupabaseNotConfiguredFailure();
  }

  @override
  Future<EmployeeProfile> updateRole(String id, AppRole role) async {
    throw const SupabaseNotConfiguredFailure();
  }

  @override
  Future<EmployeeProfile> setStatus(String id, bool isActive) async {
    throw const SupabaseNotConfiguredFailure();
  }
}

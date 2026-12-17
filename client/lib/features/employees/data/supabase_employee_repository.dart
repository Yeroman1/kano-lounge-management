import '../../auth/data/supabase_api.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/domain/auth_failures.dart';
import '../../auth/domain/employee_profile.dart';
import '../domain/employee_repository.dart';

class SupabaseEmployeeRepository implements EmployeeRepository {
  SupabaseEmployeeRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<List<EmployeeProfile>> list() async {
    final payload = await _api.get('/employees');
    final rows = payload['employees'];
    if (rows is! List) {
      throw const AuthFailure(
        'Unexpected employee list response.',
        code: 'EMPLOYEES_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(EmployeeProfile.fromJson)
        .toList(growable: false);
  }

  @override
  Future<EmployeeProfile> updateRole(String id, AppRole role) async {
    final payload = await _api.patch(
      '/employees/$id/role',
      body: {'role': role.wireValue},
    );
    return _parseEmployee(payload);
  }

  @override
  Future<EmployeeProfile> setStatus(String id, bool isActive) async {
    final payload = await _api.patch(
      '/employees/$id/status',
      body: {'isActive': isActive},
    );
    return _parseEmployee(payload);
  }

  EmployeeProfile _parseEmployee(Map<String, dynamic> payload) {
    final employee = payload['employee'];
    if (employee is! Map<String, dynamic>) {
      throw const AuthFailure(
        'Unexpected employee response.',
        code: 'EMPLOYEE_PARSE_FAILED',
      );
    }
    return EmployeeProfile.fromJson(employee);
  }
}

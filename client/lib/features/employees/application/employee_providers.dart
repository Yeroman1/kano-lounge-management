import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../auth/domain/employee_profile.dart';
import '../data/disabled_employee_repository.dart';
import '../data/supabase_employee_repository.dart';
import '../domain/employee_repository.dart';

final employeeRepositoryProvider = Provider<EmployeeRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledEmployeeRepository();
  }
  return SupabaseEmployeeRepository(api);
});

/// Admin-only employee list. Refresh with `ref.invalidate(employeesProvider)`.
final employeesProvider = FutureProvider.autoDispose<List<EmployeeProfile>>((
  ref,
) {
  return ref.watch(employeeRepositoryProvider).list();
});

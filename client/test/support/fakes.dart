import 'dart:async';

import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_failures.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_repository.dart';
import 'package:kano_lounge_client/features/auth/domain/employee_profile.dart';
import 'package:kano_lounge_client/features/employees/domain/employee_repository.dart';

EmployeeProfile testProfile({
  String id = '11111111-1111-4111-8111-111111111111',
  String fullName = 'Test User',
  String email = 'test@kano.local',
  AppRole role = AppRole.admin,
  bool isActive = true,
}) {
  return EmployeeProfile(
    id: id,
    fullName: fullName,
    email: email,
    role: role,
    isActive: isActive,
  );
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    this.isConfigured = true,
    this.restoreResult,
    this.restoreFailure,
    this.signInResult,
    this.signInFailure,
    this.fetchResult,
    this.fetchFailure,
  });

  @override
  final bool isConfigured;

  EmployeeProfile? restoreResult;
  AuthFailure? restoreFailure;
  EmployeeProfile? signInResult;
  AuthFailure? signInFailure;
  EmployeeProfile? fetchResult;
  AuthFailure? fetchFailure;

  int signInCalls = 0;
  bool signedOut = false;

  final _events = StreamController<AuthSessionEvent>.broadcast();

  @override
  Stream<AuthSessionEvent> get sessionChanges => _events.stream;

  @override
  Future<EmployeeProfile?> restoreSession() async {
    if (restoreFailure != null) {
      throw restoreFailure!;
    }
    return restoreResult;
  }

  @override
  Future<EmployeeProfile> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    if (signInFailure != null) {
      throw signInFailure!;
    }
    return signInResult ??
        testProfile(email: email, fullName: 'Signed In User');
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
    restoreResult = null;
    if (!_events.isClosed) {
      _events.add(AuthSessionEvent.signedOut);
    }
  }

  @override
  Future<EmployeeProfile> fetchProfile() async {
    if (fetchFailure != null) {
      throw fetchFailure!;
    }
    final profile = fetchResult ?? signInResult ?? restoreResult;
    if (profile == null) {
      throw const SessionExpiredFailure();
    }
    return profile;
  }

  void emit(AuthSessionEvent event) {
    if (!_events.isClosed) {
      _events.add(event);
    }
  }

  Future<void> dispose() => _events.close();
}

class FakeEmployeeRepository implements EmployeeRepository {
  FakeEmployeeRepository({List<EmployeeProfile>? employees})
    : employees = [...?employees];

  final List<EmployeeProfile> employees;
  bool updateRoleCalled = false;
  bool setStatusCalled = false;

  @override
  bool get isConfigured => true;

  @override
  Future<List<EmployeeProfile>> list() async => List.unmodifiable(employees);

  @override
  Future<EmployeeProfile> updateRole(String id, AppRole role) async {
    updateRoleCalled = true;
    final index = employees.indexWhere((employee) => employee.id == id);
    if (index == -1) {
      throw const AuthFailure(
        'Employee not found.',
        code: 'EMPLOYEE_NOT_FOUND',
      );
    }
    final current = employees[index];
    final updated = testProfile(
      id: current.id,
      fullName: current.fullName,
      email: current.email,
      role: role,
      isActive: current.isActive,
    );
    employees[index] = updated;
    return updated;
  }

  @override
  Future<EmployeeProfile> setStatus(String id, bool isActive) async {
    setStatusCalled = true;
    final index = employees.indexWhere((employee) => employee.id == id);
    if (index == -1) {
      throw const AuthFailure(
        'Employee not found.',
        code: 'EMPLOYEE_NOT_FOUND',
      );
    }
    final current = employees[index];
    final updated = testProfile(
      id: current.id,
      fullName: current.fullName,
      email: current.email,
      role: current.role,
      isActive: isActive,
    );
    employees[index] = updated;
    return updated;
  }
}

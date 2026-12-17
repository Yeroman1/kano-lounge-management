import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { writeAuditLog } from '../audit/audit.service';
import {
  AuthContext,
  EmployeeProfile,
  mapUserRow,
  USER_COLUMNS,
  UserRole,
} from '../auth/auth.service';

interface UserRow {
  id: string;
  full_name: string;
  email: string;
  phone: string | null;
  role: UserRole;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

export interface UpdateEmployeeInput {
  fullName?: string;
  phone?: string | null;
}

export interface EmployeeService {
  list(): Promise<EmployeeProfile[]>;
  getById(id: string): Promise<EmployeeProfile>;
  updateProfile(
    id: string,
    input: UpdateEmployeeInput,
    actor: AuthContext,
  ): Promise<EmployeeProfile>;
  changeRole(id: string, role: UserRole, actor: AuthContext): Promise<EmployeeProfile>;
  setStatus(id: string, isActive: boolean, actor: AuthContext): Promise<EmployeeProfile>;
}

async function assertNotLastActiveAdmin(): Promise<void> {
  const client = getSupabaseAdminClient();

  const { count, error } = await client
    .from('users')
    .select('id', { count: 'exact', head: true })
    .eq('role', 'admin')
    .eq('is_active', true);

  if (error) {
    throw new AppError(
      500,
      'ADMIN_COUNT_FAILED',
      'Unable to verify administrator accounts.',
    );
  }

  if ((count ?? 0) <= 1) {
    throw new AppError(
      400,
      'LAST_ADMIN_PROTECTED',
      'At least one active administrator must remain.',
    );
  }
}

export class SupabaseEmployeeService implements EmployeeService {
  async list(): Promise<EmployeeProfile[]> {
    const client = getSupabaseAdminClient();

    const { data, error } = await client
      .from('users')
      .select(USER_COLUMNS)
      .order('created_at', { ascending: false });

    if (error) {
      throw new AppError(500, 'EMPLOYEE_LIST_FAILED', 'Unable to load employees.');
    }

    return ((data ?? []) as UserRow[]).map(mapUserRow);
  }

  async getById(id: string): Promise<EmployeeProfile> {
    const client = getSupabaseAdminClient();

    const { data, error } = await client
      .from('users')
      .select(USER_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(500, 'EMPLOYEE_LOOKUP_FAILED', 'Unable to load employee.');
    }

    if (!data) {
      throw new AppError(404, 'EMPLOYEE_NOT_FOUND', 'Employee not found.');
    }

    return mapUserRow(data as UserRow);
  }

  async updateProfile(
    id: string,
    input: UpdateEmployeeInput,
    actor: AuthContext,
  ): Promise<EmployeeProfile> {
    const client = getSupabaseAdminClient();
    const before = await this.getById(id);

    const updates: Record<string, unknown> = {};
    if (input.fullName !== undefined) {
      updates.full_name = input.fullName;
    }
    if (input.phone !== undefined) {
      updates.phone = input.phone;
    }

    const { data, error } = await client
      .from('users')
      .update(updates)
      .eq('id', id)
      .select(USER_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(500, 'EMPLOYEE_UPDATE_FAILED', 'Unable to update employee.');
    }

    const profile = mapUserRow(data as UserRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'employee.profile.updated',
      entityType: 'user',
      entityId: profile.id,
      metadata: {
        before: { fullName: before.fullName, phone: before.phone },
        after: { fullName: profile.fullName, phone: profile.phone },
      },
    });

    return profile;
  }

  async changeRole(
    id: string,
    role: UserRole,
    actor: AuthContext,
  ): Promise<EmployeeProfile> {
    if (id === actor.userId) {
      throw new AppError(
        400,
        'SELF_ROLE_CHANGE_FORBIDDEN',
        'Administrators cannot change their own role.',
      );
    }

    const client = getSupabaseAdminClient();
    const before = await this.getById(id);

    if (before.role === role) {
      return before;
    }

    if (before.role === 'admin' && before.isActive) {
      await assertNotLastActiveAdmin();
    }

    const { data, error } = await client
      .from('users')
      .update({ role })
      .eq('id', id)
      .select(USER_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(500, 'EMPLOYEE_ROLE_UPDATE_FAILED', 'Unable to update role.');
    }

    const profile = mapUserRow(data as UserRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'employee.role.changed',
      entityType: 'user',
      entityId: profile.id,
      metadata: { before: before.role, after: profile.role },
    });

    return profile;
  }

  async setStatus(
    id: string,
    isActive: boolean,
    actor: AuthContext,
  ): Promise<EmployeeProfile> {
    if (id === actor.userId && !isActive) {
      throw new AppError(
        400,
        'SELF_DEACTIVATION_FORBIDDEN',
        'Administrators cannot deactivate their own account.',
      );
    }

    const client = getSupabaseAdminClient();
    const before = await this.getById(id);

    if (before.isActive === isActive) {
      return before;
    }

    if (before.role === 'admin' && before.isActive && !isActive) {
      await assertNotLastActiveAdmin();
    }

    const { error: authError } = await client.auth.admin.updateUserById(id, {
      ban_duration: isActive ? 'none' : '876000h',
    });

    if (authError) {
      throw new AppError(
        500,
        'AUTH_STATUS_SYNC_FAILED',
        'Unable to update the employee login status.',
      );
    }

    const { data, error } = await client
      .from('users')
      .update({ is_active: isActive })
      .eq('id', id)
      .select(USER_COLUMNS)
      .single();

    if (error || !data) {
      try {
        await client.auth.admin.updateUserById(id, {
          ban_duration: before.isActive ? 'none' : '876000h',
        });
      } catch {
        // Best-effort compensation. The profile flag remains authoritative.
      }

      throw new AppError(
        500,
        'EMPLOYEE_STATUS_UPDATE_FAILED',
        'Unable to update employee status.',
      );
    }

    const profile = mapUserRow(data as UserRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: isActive ? 'employee.reactivated' : 'employee.deactivated',
      entityType: 'user',
      entityId: profile.id,
      metadata: { before: before.isActive, after: profile.isActive },
    });

    return profile;
  }
}

export const employeeService = new SupabaseEmployeeService();

import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';
import { errorHandler } from '../src/middleware/errorHandler';
import { createAuthRouter } from '../src/modules/auth/auth.routes';
import {
  AuthContext,
  EmployeeProfile,
  USER_ROLES,
  UserRole,
} from '../src/modules/auth/auth.service';
import { createEmployeesRouter } from '../src/modules/employees/employees.routes';
import {
  EmployeeService,
  UpdateEmployeeInput,
} from '../src/modules/employees/employees.service';
import { AppError } from '../src/utils/appError';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const TARGET_ID = '22222222-2222-4222-8222-222222222222';

/** Service stub that records nothing and only succeeds for admin flows. */
class StubEmployeeService implements EmployeeService {
  async list(): Promise<EmployeeProfile[]> {
    return [makeProfile()];
  }

  async getById(id: string): Promise<EmployeeProfile> {
    return makeProfile({ id });
  }

  async updateProfile(
    id: string,
    _input: UpdateEmployeeInput,
    _actor: AuthContext,
  ): Promise<EmployeeProfile> {
    return makeProfile({ id });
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
    return makeProfile({ id, role });
  }

  async setStatus(
    id: string,
    isActive: boolean,
    _actor: AuthContext,
  ): Promise<EmployeeProfile> {
    return makeProfile({ id, isActive });
  }
}

function fakeAuth(role: UserRole): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: ACTOR_ID, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(role: UserRole): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/me', createAuthRouter(fakeAuth(role)));
  app.use(
    '/api/v1/employees',
    createEmployeesRouter(new StubEmployeeService(), fakeAuth(role)),
  );
  app.use(errorHandler);
  return app;
}

const nonAdminRoles = USER_ROLES.filter((role) => role !== 'admin');

test('all five roles can read their own /me profile', async () => {
  for (const role of USER_ROLES) {
    await withServer(buildApp(role), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/me`);
      assert.equal(response.status, 200, `role ${role} should read /me`);

      const body = (await response.json()) as { user: { role: string } };
      assert.equal(body.user.role, role);
    });
  }
});

test('only admin can list employees', async () => {
  await withServer(buildApp('admin'), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/employees`);
    assert.equal(response.status, 200);
  });

  for (const role of nonAdminRoles) {
    await withServer(buildApp(role), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/employees`);
      assert.equal(response.status, 403, `role ${role} must not list employees`);
    });
  }
});

test('no role can create employees through the HTTP API', async () => {
  for (const role of USER_ROLES) {
    await withServer(buildApp(role), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/employees`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ email: 'matrix@kano.local' }),
      });
      assert.equal(
        response.status,
        404,
        `role ${role} must not have an employee creation endpoint`,
      );
    });
  }
});

test('only admin can change another employee role (priv escalation blocked)', async () => {
  await withServer(buildApp('admin'), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/employees/${TARGET_ID}/role`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ role: 'admin' }),
      },
    );
    assert.equal(response.status, 200);
  });

  for (const role of nonAdminRoles) {
    await withServer(buildApp(role), async (baseUrl) => {
      const response = await fetch(
        `${baseUrl}/api/v1/employees/${TARGET_ID}/role`,
        {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ role: 'admin' }),
        },
      );
      assert.equal(
        response.status,
        403,
        `role ${role} must not change roles`,
      );
    });
  }
});

test('non-admin roles cannot read another employee profile (IDOR blocked)', async () => {
  for (const role of nonAdminRoles) {
    await withServer(buildApp(role), async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/employees/${TARGET_ID}`);
      assert.equal(response.status, 403, `role ${role} must not read others`);
    });
  }
});

import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';
import {
  AuthContext,
  EmployeeProfile,
  UserRole,
} from '../src/modules/auth/auth.service';
import { errorHandler } from '../src/middleware/errorHandler';
import { createEmployeesRouter } from '../src/modules/employees/employees.routes';
import {
  EmployeeService,
  UpdateEmployeeInput,
} from '../src/modules/employees/employees.service';
import { AppError } from '../src/utils/appError';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const TARGET_ID = '22222222-2222-4222-8222-222222222222';

class FakeEmployeeService implements EmployeeService {
  public statusChanges: Array<{ id: string; isActive: boolean }> = [];

  async list(): Promise<EmployeeProfile[]> {
    return [makeProfile()];
  }

  async getById(id: string): Promise<EmployeeProfile> {
    return makeProfile({ id });
  }

  async updateProfile(
    id: string,
    input: UpdateEmployeeInput,
    _actor: AuthContext,
  ): Promise<EmployeeProfile> {
    return makeProfile({
      id,
      fullName: input.fullName ?? 'Test User',
      phone: input.phone ?? null,
    });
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
    actor: AuthContext,
  ): Promise<EmployeeProfile> {
    if (id === actor.userId && !isActive) {
      throw new AppError(
        400,
        'SELF_DEACTIVATION_FORBIDDEN',
        'Administrators cannot deactivate their own account.',
      );
    }
    this.statusChanges.push({ id, isActive });
    return makeProfile({ id, isActive });
  }
}

function fakeAuth(role: UserRole, userId: string = ACTOR_ID): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: userId, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(
  role: UserRole,
  service: FakeEmployeeService,
  userId?: string,
): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/employees', createEmployeesRouter(service, fakeAuth(role, userId)));
  app.use(errorHandler);
  return app;
}

test('no in-app employee creation endpoint is exposed', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/employees`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email: 'new@kano.local' }),
    });

    assert.equal(response.status, 404);
  });
});

test('admin can list employees', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/employees`);
    assert.equal(response.status, 200);
    const body = (await response.json()) as { employees: unknown[] };
    assert.equal(body.employees.length, 1);
  });
});

test('non-admin cannot list employees', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('baker', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/employees`);
    assert.equal(response.status, 403);
  });
});

test('waiter cannot read another employee profile', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('waiter', service), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/employees/${TARGET_ID}`);
    assert.equal(response.status, 403);
  });
});

test('admin cannot change their own role', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('admin', service, TARGET_ID), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/employees/${TARGET_ID}/role`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ role: 'waiter' }),
      },
    );

    assert.equal(response.status, 400);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'SELF_ROLE_CHANGE_FORBIDDEN');
  });
});

test('admin cannot deactivate their own account', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('admin', service, TARGET_ID), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/employees/${TARGET_ID}/status`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ isActive: false }),
      },
    );

    assert.equal(response.status, 400);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'SELF_DEACTIVATION_FORBIDDEN');
  });
});

test('admin can change another employee role', async () => {
  const service = new FakeEmployeeService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/employees/${TARGET_ID}/role`,
      {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ role: 'bakery_cashier' }),
      },
    );

    assert.equal(response.status, 200);
    const body = (await response.json()) as { employee: { role: string } };
    assert.equal(body.employee.role, 'bakery_cashier');
  });
});

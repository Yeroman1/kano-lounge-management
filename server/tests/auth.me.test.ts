import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';
import { createAuthenticate } from '../src/modules/auth/auth.middleware';
import { createAuthRouter } from '../src/modules/auth/auth.routes';
import { AuthDependencies, UserRole } from '../src/modules/auth/auth.service';
import { errorHandler } from '../src/middleware/errorHandler';
import { makeProfile, withServer } from './support/server';

function fakeAuth(role: UserRole): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(auth: RequestHandler): Express {
  const app = express();
  app.use('/api/v1/me', createAuthRouter(auth));
  app.use(errorHandler);
  return app;
}

test('GET /me returns the authenticated employee own profile', async () => {
  await withServer(buildApp(fakeAuth('drinks_cashier')), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/me`);
    assert.equal(response.status, 200);

    const body = (await response.json()) as {
      user: { role: string; email: string; isActive: boolean };
    };
    assert.equal(body.user.role, 'drinks_cashier');
    assert.equal(body.user.isActive, true);
  });
});

test('GET /me without a token returns 401 AUTH_REQUIRED', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => {
      throw new Error('should not run without a token');
    },
    loadProfile: async () => null,
  };

  await withServer(
    buildApp(createAuthenticate(deps)),
    async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/me`);
      assert.equal(response.status, 401);
      const body = (await response.json()) as { error: { code: string } };
      assert.equal(body.error.code, 'AUTH_REQUIRED');
    },
  );
});

test('GET /me rejects an inactive employee account', async () => {
  const profile = makeProfile({ isActive: false, role: 'waiter' });
  const deps: AuthDependencies = {
    verifyAccessToken: async () => ({ id: profile.id, email: profile.email }),
    loadProfile: async () => profile,
  };

  await withServer(
    buildApp(createAuthenticate(deps)),
    async (baseUrl) => {
      const response = await fetch(`${baseUrl}/api/v1/me`, {
        headers: { authorization: 'Bearer valid-token' },
      });
      assert.equal(response.status, 403);
      const body = (await response.json()) as { error: { code: string } };
      assert.equal(body.error.code, 'ACCOUNT_INACTIVE');
    },
  );
});

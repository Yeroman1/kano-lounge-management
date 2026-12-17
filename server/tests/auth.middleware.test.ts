import assert from 'node:assert/strict';
import test from 'node:test';
import express, { Express } from 'express';
import { createAuthenticate } from '../src/modules/auth/auth.middleware';
import { AuthDependencies } from '../src/modules/auth/auth.service';
import { errorHandler } from '../src/middleware/errorHandler';
import { AppError } from '../src/utils/appError';
import { makeProfile, withServer } from './support/server';

function buildApp(deps: AuthDependencies): Express {
  const app = express();
  app.get('/protected', createAuthenticate(deps), (req, res) => {
    res.status(200).json({ auth: req.auth });
  });
  app.use(errorHandler);
  return app;
}

test('missing authentication token returns 401 AUTH_REQUIRED', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => {
      throw new Error('verification should not run without a token');
    },
    loadProfile: async () => null,
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`);
    assert.equal(response.status, 401);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'AUTH_REQUIRED');
  });
});

test('malformed authorization header returns 401 AUTH_REQUIRED', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => {
      throw new Error('verification should not run for a malformed header');
    },
    loadProfile: async () => null,
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`, {
      headers: { authorization: 'Token abc' },
    });
    assert.equal(response.status, 401);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'AUTH_REQUIRED');
  });
});

test('invalid or expired token returns 401 INVALID_TOKEN', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => {
      throw new AppError(401, 'INVALID_TOKEN', 'Invalid or expired access token.');
    },
    loadProfile: async () => makeProfile(),
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`, {
      headers: { authorization: 'Bearer expired-token' },
    });
    assert.equal(response.status, 401);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'INVALID_TOKEN');
  });
});

test('authenticated user without an employee profile is rejected', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => ({ id: 'unknown-user', email: null }),
    loadProfile: async () => null,
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`, {
      headers: { authorization: 'Bearer valid-token' },
    });
    assert.equal(response.status, 403);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'ACCOUNT_NOT_PROVISIONED');
  });
});

test('inactive employee is rejected even with a valid token', async () => {
  const deps: AuthDependencies = {
    verifyAccessToken: async () => ({ id: makeProfile().id, email: 'test@kano.local' }),
    loadProfile: async () => makeProfile({ isActive: false }),
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`, {
      headers: { authorization: 'Bearer valid-token' },
    });
    assert.equal(response.status, 403);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'ACCOUNT_INACTIVE');
  });
});

test('active employee receives trusted auth context', async () => {
  const profile = makeProfile({ role: 'baker', fullName: 'Baker One' });
  const deps: AuthDependencies = {
    verifyAccessToken: async () => ({ id: profile.id, email: profile.email }),
    loadProfile: async () => profile,
  };

  await withServer(buildApp(deps), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/protected`, {
      headers: { authorization: 'Bearer valid-token' },
    });
    assert.equal(response.status, 200);

    const body = (await response.json()) as {
      auth: { userId: string; role: string; profile: { fullName: string } };
    };
    assert.equal(body.auth.userId, profile.id);
    assert.equal(body.auth.role, 'baker');
    assert.equal(body.auth.profile.fullName, 'Baker One');
  });
});

import assert from 'node:assert/strict';
import test from 'node:test';
import express, { Express, NextFunction, Request, Response } from 'express';
import { requireRole } from '../src/middleware/requireRole';
import { UserRole } from '../src/modules/auth/auth.service';
import { errorHandler } from '../src/middleware/errorHandler';
import { makeProfile, withServer } from './support/server';

function buildApp(role: UserRole | null): Express {
  const app = express();

  app.get(
    '/admin',
    (req: Request, _res: Response, next: NextFunction) => {
      if (role) {
        const profile = makeProfile({ role });
        req.auth = {
          userId: profile.id,
          email: profile.email,
          role: profile.role,
          profile,
        };
      }
      next();
    },
    requireRole('admin'),
    (_req, res) => {
      res.status(200).json({ ok: true });
    },
  );

  app.use(errorHandler);
  return app;
}

test('admin role passes an admin-only guard', async () => {
  await withServer(buildApp('admin'), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/admin`);
    assert.equal(response.status, 200);
  });
});

test('waiter role is denied an admin-only guard', async () => {
  await withServer(buildApp('waiter'), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/admin`);
    assert.equal(response.status, 403);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'FORBIDDEN');
  });
});

test('missing auth context is denied by role guard', async () => {
  await withServer(buildApp(null), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/admin`);
    assert.equal(response.status, 401);
    const body = (await response.json()) as { error: { code: string } };
    assert.equal(body.error.code, 'AUTH_REQUIRED');
  });
});

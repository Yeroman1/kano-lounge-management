import assert from 'node:assert/strict';
import test from 'node:test';
import express from 'express';
import { createApp } from '../src/app';
import { errorHandler } from '../src/middleware/errorHandler';
import { env } from '../src/config/env';
import { withServer } from './support/server';

test('createApp enables trust proxy for reverse-proxy rate limiting', () => {
  const app = createApp();
  assert.equal(app.get('trust proxy'), 1);
});

test('errorHandler masks unhandled internal error details when NODE_ENV=production', async () => {
  const originalEnv = env.NODE_ENV;
  (env as { NODE_ENV: 'development' | 'test' | 'production' }).NODE_ENV =
    'production';

  try {
    const app = express();
    app.get('/boom', () => {
      throw new Error('sensitive database host secret');
    });
    app.use(errorHandler);

    await withServer(app, async (baseUrl) => {
      const response = await fetch(`${baseUrl}/boom`);
      assert.equal(response.status, 500);
      const body = (await response.json()) as {
        error: { code: string; message: string };
      };
      assert.equal(body.error.code, 'INTERNAL_SERVER_ERROR');
      assert.equal(body.error.message, 'Internal server error.');
      assert.equal(body.error.message.includes('sensitive'), false);
    });
  } finally {
    (env as { NODE_ENV: 'development' | 'test' | 'production' }).NODE_ENV =
      originalEnv;
  }
});

import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { env } from './config/env';
import { errorHandler } from './middleware/errorHandler';
import { notFoundHandler } from './middleware/notFoundHandler';
import { apiLimiter, authLimiter } from './middleware/rateLimiters';
import { requestLogger } from './middleware/requestLogger';
import { apiV1Router } from './routes';

export function createApp(): express.Express {
  const app = express();

  app.set('trust proxy', 1);

  if (env.NODE_ENV === 'production' && env.CORS_ORIGIN === '*') {
    console.warn(
      'WARNING: CORS_ORIGIN is set to "*" in production. Configure explicit allowed origins.',
    );
  }

  app.use(helmet());
  app.use(
    cors({
      origin: env.CORS_ORIGIN === '*' ? true : env.CORS_ORIGIN.split(',').map((s) => s.trim()),
      credentials: true,
    }),
  );
  app.use(express.json({ limit: '1mb' }));
  app.use(requestLogger);

  app.use('/api/v1', apiLimiter);
  app.use('/api/v1/me', authLimiter);
  app.use('/api/v1', apiV1Router);

  app.use(notFoundHandler);
  app.use(errorHandler);

  return app;
}


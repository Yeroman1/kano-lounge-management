import { RequestHandler, Router } from 'express';
import { authenticate } from './auth.middleware';
import { getMe } from './auth.controller';

export function createAuthRouter(auth: RequestHandler = authenticate): Router {
  const router = Router();
  router.get('/', auth, getMe);
  return router;
}

export const authRouter = createAuthRouter();

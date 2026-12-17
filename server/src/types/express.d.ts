import type { AuthContext } from '../modules/auth/auth.service';

declare global {
  namespace Express {
    interface Request {
      auth?: AuthContext;
    }
  }
}

export {};

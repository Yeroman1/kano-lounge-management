import { RequestHandler } from 'express';
import { UserRole } from '../modules/auth/auth.service';
import { AppError } from '../utils/appError';

/**
 * Reusable role-authorization middleware.
 *
 * The role is always read from the trusted server-side context populated by
 * the authentication middleware. Client-supplied role values are never used.
 */
export function requireRole(...allowedRoles: UserRole[]): RequestHandler {
  return (req, _res, next) => {
    if (!req.auth) {
      next(new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.'));
      return;
    }

    if (!allowedRoles.includes(req.auth.role)) {
      next(
        new AppError(
          403,
          'FORBIDDEN',
          'You do not have permission to perform this action.',
        ),
      );
      return;
    }

    next();
  };
}

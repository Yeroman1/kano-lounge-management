import { RequestHandler } from 'express';
import { AppError } from '../../utils/appError';
import {
  AuthDependencies,
  defaultAuthDependencies,
} from './auth.service';

/** Extracts a bearer token from an Authorization header value. */
export function extractBearerToken(header: string | undefined): string | null {
  if (!header) {
    return null;
  }

  const [scheme, ...rest] = header.trim().split(/\s+/);
  if (scheme?.toLowerCase() !== 'bearer' || rest.length !== 1) {
    return null;
  }

  const token = rest[0].trim();
  return token.length > 0 ? token : null;
}

/**
 * Builds authentication middleware.
 *
 * Verifies the Supabase access token, loads the employee profile, rejects
 * inactive accounts, and attaches the trusted auth context to the request.
 * The dependencies are injectable so authorization logic can be tested
 * without a live Supabase project.
 */
export function createAuthenticate(
  deps: AuthDependencies = defaultAuthDependencies,
): RequestHandler {
  return async (req, _res, next) => {
    try {
      const token = extractBearerToken(req.header('authorization'));
      if (!token) {
        throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
      }

      const authUser = await deps.verifyAccessToken(token);
      const profile = await deps.loadProfile(authUser.id);

      if (!profile) {
        throw new AppError(
          403,
          'ACCOUNT_NOT_PROVISIONED',
          'No employee profile is linked to this account.',
        );
      }

      if (!profile.isActive) {
        throw new AppError(
          403,
          'ACCOUNT_INACTIVE',
          'This employee account has been deactivated.',
        );
      }

      req.auth = {
        userId: profile.id,
        email: profile.email,
        role: profile.role,
        profile,
      };

      next();
    } catch (error) {
      next(error);
    }
  };
}

export const authenticate = createAuthenticate();

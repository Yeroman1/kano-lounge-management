import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';

/** Returns the authenticated employee's own profile and trusted role. */
export function getMe(req: Request, res: Response): void {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }

  res.status(200).json({ user: req.auth.profile });
}

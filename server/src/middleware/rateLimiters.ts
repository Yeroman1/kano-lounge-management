import rateLimit from 'express-rate-limit';
import { Request, Response } from 'express';

function rateLimited(_req: Request, res: Response): void {
  res.status(429).json({
    error: {
      code: 'RATE_LIMITED',
      message: 'Too many requests. Please try again later.',
    },
  });
}

/** Broad protection for the versioned API. */
export const apiLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 600,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Strict protection for privileged employee account mutations. */
export const employeeWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 30,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Protection for privileged menu/category mutations and image uploads. */
export const menuWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 60,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Protection for ingredient, stock, and recipe mutations. */
export const inventoryWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 60,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Protection for production batch mutations. */
export const productionWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 120,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Protection for waiter order creation and lifecycle updates. */
export const orderWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 120,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/** Protection for department fulfillment issuance transactions. */
export const fulfillmentWriteLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 120,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

/**
 * Protection for authentication/session endpoints.
 *
 * Login itself is performed directly against Supabase Auth (which enforces its
 * own brute-force rate limits); this limiter covers the authenticated session
 * lookup endpoint exposed by this API.
 */
/** Protection for report export generation (CSV/PDF). */
export const reportExportLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 60,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 120,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  handler: rateLimited,
});

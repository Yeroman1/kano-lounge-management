import { NextFunction, Request, Response } from 'express';
import { ZodError } from 'zod';
import { env } from '../config/env';
import { AppError } from '../utils/appError';

export function errorHandler(
  err: unknown,
  _req: Request,
  res: Response,
  _next: NextFunction,
): void {
  if (err instanceof ZodError) {
    res.status(400).json({
      error: {
        code: 'VALIDATION_ERROR',
        message: 'Request validation failed.',
        details: err.flatten().fieldErrors,
      },
    });
    return;
  }

  if (err instanceof AppError) {
    res.status(err.statusCode).json({
      error: {
        code: err.code,
        message: err.message,
        ...(err.details !== undefined ? { details: err.details } : {}),
      },
    });
    return;
  }

  const parserError = err as { type?: string };
  if (parserError?.type === 'entity.too.large') {
    res.status(413).json({
      error: {
        code: 'IMAGE_TOO_LARGE',
        message: 'The uploaded file is too large.',
      },
    });
    return;
  }

  if (parserError?.type === 'entity.parse.failed') {
    res.status(400).json({
      error: {
        code: 'INVALID_REQUEST_BODY',
        message: 'The request body is not valid JSON.',
      },
    });
    return;
  }

  const message =
    err instanceof Error ? err.message : 'An unexpected internal error occurred.';

  console.error('Unhandled error:', err);

  res.status(500).json({
    error: {
      code: 'INTERNAL_SERVER_ERROR',
      message: env.NODE_ENV === 'production' ? 'Internal server error.' : message,
    },
  });
}


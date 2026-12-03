import { NextFunction, Request, RequestHandler, Response } from 'express';
import { ZodSchema } from 'zod';

type ValidationTarget = 'body' | 'query' | 'params';

function validatePart(target: ValidationTarget, schema: ZodSchema): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const result = schema.safeParse(req[target]);
    if (!result.success) {
      next(result.error);
      return;
    }
    req[target] = result.data;
    next();
  };
}

export const validateBody = (schema: ZodSchema): RequestHandler => validatePart('body', schema);
export const validateQuery = (schema: ZodSchema): RequestHandler => validatePart('query', schema);
export const validateParams = (schema: ZodSchema): RequestHandler => validatePart('params', schema);


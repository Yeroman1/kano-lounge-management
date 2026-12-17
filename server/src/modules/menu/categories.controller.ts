import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CategoryStatusBody,
  CreateCategoryBody,
  ListCategoriesQuery,
  UpdateCategoryBody,
} from './categories.schemas';
import { CategoryService } from './categories.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function categoryIdFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid category id is required.');
  }
  return value;
}

export interface CategoriesController {
  list(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  setStatus(req: Request, res: Response): Promise<void>;
}

export function createCategoriesController(
  service: CategoryService,
): CategoriesController {
  return {
    async list(req, res) {
      const categories = await service.list(
        actorFrom(req),
        req.query as unknown as ListCategoriesQuery,
      );
      res.status(200).json({ categories });
    },

    async create(req, res) {
      const body = req.body as CreateCategoryBody;
      const category = await service.create(body, actorFrom(req));
      res.status(201).json({ category });
    },

    async update(req, res) {
      const body = req.body as UpdateCategoryBody;
      const category = await service.update(
        categoryIdFrom(req),
        body,
        actorFrom(req),
      );
      res.status(200).json({ category });
    },

    async setStatus(req, res) {
      const body = req.body as CategoryStatusBody;
      const category = await service.setStatus(
        categoryIdFrom(req),
        body,
        actorFrom(req),
      );
      res.status(200).json({ category });
    },
  };
}

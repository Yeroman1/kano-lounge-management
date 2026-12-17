import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CreateProductBody,
  ListProductsQuery,
  ProductAvailabilityBody,
  ProductStatusBody,
  UpdateProductBody,
} from './products.schemas';
import { ProductService } from './products.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function productIdFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid product id is required.');
  }
  return value;
}

export interface ProductsController {
  list(req: Request, res: Response): Promise<void>;
  getById(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  setStatus(req: Request, res: Response): Promise<void>;
  setAvailability(req: Request, res: Response): Promise<void>;
  uploadImage(req: Request, res: Response): Promise<void>;
  removeImage(req: Request, res: Response): Promise<void>;
  history(req: Request, res: Response): Promise<void>;
}

export function createProductsController(
  service: ProductService,
): ProductsController {
  return {
    async list(req, res) {
      const result = await service.list(
        actorFrom(req),
        req.query as unknown as ListProductsQuery,
      );
      res.status(200).json(result);
    },

    async getById(req, res) {
      const product = await service.getById(productIdFrom(req), actorFrom(req));
      res.status(200).json({ product });
    },

    async create(req, res) {
      const body = req.body as CreateProductBody;
      const product = await service.create(body, actorFrom(req));
      res.status(201).json({ product });
    },

    async update(req, res) {
      const body = req.body as UpdateProductBody;
      const product = await service.update(
        productIdFrom(req),
        body,
        actorFrom(req),
      );
      res.status(200).json({ product });
    },

    async setStatus(req, res) {
      const body = req.body as ProductStatusBody;
      const product = await service.setStatus(
        productIdFrom(req),
        body,
        actorFrom(req),
      );
      res.status(200).json({ product });
    },

    async setAvailability(req, res) {
      const body = req.body as ProductAvailabilityBody;
      const product = await service.setAvailability(
        productIdFrom(req),
        body,
        actorFrom(req),
      );
      res.status(200).json({ product });
    },

    async uploadImage(req, res) {
      const product = await service.uploadImage(
        productIdFrom(req),
        req.body,
        req.header('content-type'),
        actorFrom(req),
      );
      res.status(200).json({ product });
    },

    async removeImage(req, res) {
      const product = await service.removeImage(
        productIdFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ product });
    },

    async history(req, res) {
      const history = await service.history(productIdFrom(req));
      res.status(200).json({ history });
    },
  };
}

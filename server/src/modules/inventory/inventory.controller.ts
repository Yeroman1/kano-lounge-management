import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CreateIngredientBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  ListIngredientsQuerySchema,
  ProductStockAdjustmentBody,
  StockMovementsQuery,
  UpdateIngredientBody,
} from './inventory.schemas';
import { InventoryService } from './inventory.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function idFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid id is required.');
  }
  return value;
}

function productIdFrom(req: Request): string {
  const value = req.params.productId;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid product id is required.');
  }
  return value;
}

export interface InventoryController {
  list(req: Request, res: Response): Promise<void>;
  getById(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  setStatus(req: Request, res: Response): Promise<void>;
  recordPurchase(req: Request, res: Response): Promise<void>;
  adjustStock(req: Request, res: Response): Promise<void>;
  listMovements(req: Request, res: Response): Promise<void>;
  listProductStock(req: Request, res: Response): Promise<void>;
  adjustProductStock(req: Request, res: Response): Promise<void>;
}

export function createInventoryController(
  service: InventoryService,
): InventoryController {
  return {
    async list(req, res) {
      const ingredients = await service.list(
        actorFrom(req),
        req.query as unknown as ListIngredientsQuerySchema,
      );
      res.status(200).json({ ingredients });
    },

    async getById(req, res) {
      const ingredient = await service.getById(idFrom(req), actorFrom(req));
      res.status(200).json({ ingredient });
    },

    async create(req, res) {
      const ingredient = await service.create(
        req.body as CreateIngredientBody,
        actorFrom(req),
      );
      res.status(201).json({ ingredient });
    },

    async update(req, res) {
      const ingredient = await service.update(
        idFrom(req),
        req.body as UpdateIngredientBody,
        actorFrom(req),
      );
      res.status(200).json({ ingredient });
    },

    async setStatus(req, res) {
      const ingredient = await service.setStatus(
        idFrom(req),
        req.body as IngredientStatusBody,
        actorFrom(req),
      );
      res.status(200).json({ ingredient });
    },

    async recordPurchase(req, res) {
      const ingredient = await service.recordPurchase(
        idFrom(req),
        req.body as IngredientPurchaseBody,
        actorFrom(req),
      );
      res.status(200).json({ ingredient });
    },

    async adjustStock(req, res) {
      const ingredient = await service.adjustStock(
        idFrom(req),
        req.body as IngredientAdjustmentBody,
        actorFrom(req),
      );
      res.status(200).json({ ingredient });
    },

    async listMovements(req, res) {
      const query = req.query as unknown as StockMovementsQuery;
      const movements = await service.listMovements(
        idFrom(req),
        actorFrom(req),
        query.limit,
      );
      res.status(200).json({ movements });
    },

    async listProductStock(req, res) {
      const productStock = await service.listProductStock(actorFrom(req));
      res.status(200).json({ productStock });
    },

    async adjustProductStock(req, res) {
      const productStock = await service.adjustProductStock(
        productIdFrom(req),
        req.body as ProductStockAdjustmentBody,
        actorFrom(req),
      );
      res.status(200).json({ productStock });
    },
  };
}

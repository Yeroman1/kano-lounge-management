import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CreateIngredientBody,
  CreateInventoryCategoryBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  InventoryCategoryStatusBody,
  ListAllMovementsQuery,
  ListIngredientsQuerySchema,
  ListInventoryCategoriesQuery,
  ListReceiptsQuery,
  LowStockQuery,
  ProductStockAdjustmentBody,
  RecordInventoryAdjustmentBody,
  RecordReceiptBody,
  ReverseMovementBody,
  StockMovementsQuery,
  UpdateIngredientBody,
  UpdateInventoryCategoryBody,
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
  listCategories(req: Request, res: Response): Promise<void>;
  createCategory(req: Request, res: Response): Promise<void>;
  updateCategory(req: Request, res: Response): Promise<void>;
  setCategoryStatus(req: Request, res: Response): Promise<void>;
  recordReceipt(req: Request, res: Response): Promise<void>;
  listReceipts(req: Request, res: Response): Promise<void>;
  adjustIngredientStock(req: Request, res: Response): Promise<void>;
  adjustProductStockDetailed(req: Request, res: Response): Promise<void>;
  listAllMovements(req: Request, res: Response): Promise<void>;
  reverseMovement(req: Request, res: Response): Promise<void>;
  listLowStock(req: Request, res: Response): Promise<void>;
  getValuation(req: Request, res: Response): Promise<void>;
  getSummary(req: Request, res: Response): Promise<void>;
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

    async listCategories(req, res) {
      const categories = await service.listCategories(
        actorFrom(req),
        req.query as unknown as ListInventoryCategoriesQuery,
      );
      res.status(200).json({ categories });
    },

    async createCategory(req, res) {
      const category = await service.createCategory(
        req.body as CreateInventoryCategoryBody,
        actorFrom(req),
      );
      res.status(201).json({ category });
    },

    async updateCategory(req, res) {
      const category = await service.updateCategory(
        idFrom(req),
        req.body as UpdateInventoryCategoryBody,
        actorFrom(req),
      );
      res.status(200).json({ category });
    },

    async setCategoryStatus(req, res) {
      const category = await service.setCategoryStatus(
        idFrom(req),
        req.body as InventoryCategoryStatusBody,
        actorFrom(req),
      );
      res.status(200).json({ category });
    },

    async recordReceipt(req, res) {
      const result = await service.recordReceipt(
        idFrom(req),
        req.body as RecordReceiptBody,
        actorFrom(req),
      );
      res.status(result.replayed ? 200 : 201).json(result);
    },

    async listReceipts(req, res) {
      const receipts = await service.listReceipts(
        actorFrom(req),
        req.query as unknown as ListReceiptsQuery,
      );
      res.status(200).json({ receipts });
    },

    async adjustIngredientStock(req, res) {
      const result = await service.adjustIngredient(
        idFrom(req),
        req.body as RecordInventoryAdjustmentBody,
        actorFrom(req),
      );
      res.status(200).json(result);
    },

    async adjustProductStockDetailed(req, res) {
      const result = await service.adjustProductStockDetailed(
        productIdFrom(req),
        req.body as RecordInventoryAdjustmentBody,
        actorFrom(req),
      );
      res.status(200).json(result);
    },

    async listAllMovements(req, res) {
      const movements = await service.listAllMovements(
        actorFrom(req),
        req.query as unknown as ListAllMovementsQuery,
      );
      res.status(200).json({ movements });
    },

    async reverseMovement(req, res) {
      const reversal = await service.reverseMovement(
        idFrom(req),
        req.body as ReverseMovementBody,
        actorFrom(req),
      );
      res.status(200).json({ reversal });
    },

    async listLowStock(req, res) {
      const alerts = await service.listLowStock(
        actorFrom(req),
        req.query as unknown as LowStockQuery,
      );
      res.status(200).json({ alerts });
    },

    async getValuation(req, res) {
      const valuation = await service.getValuation(actorFrom(req));
      res.status(200).json({ valuation });
    },

    async getSummary(req, res) {
      const summary = await service.getSummary(actorFrom(req));
      res.status(200).json({ summary });
    },
  };
}

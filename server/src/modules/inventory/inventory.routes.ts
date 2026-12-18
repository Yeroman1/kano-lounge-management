import { RequestHandler, Router } from 'express';
import { inventoryWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createInventoryController } from './inventory.controller';
import {
  createIngredientSchema,
  ingredientAdjustmentSchema,
  ingredientIdSchema,
  ingredientPurchaseSchema,
  ingredientStatusSchema,
  listIngredientsQuerySchema,
  productIdSchema,
  productStockAdjustmentSchema,
  stockMovementsQuerySchema,
  updateIngredientSchema,
} from './inventory.schemas';
import { inventoryService, InventoryService } from './inventory.service';

export function createIngredientsRouter(
  service: InventoryService = inventoryService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createInventoryController(service);

  router.use(auth);

  router.get(
    '/',
    requireRole('admin', 'baker'),
    validateQuery(listIngredientsQuerySchema),
    asyncHandler(controller.list),
  );
  router.get(
    '/:id/movements',
    requireRole('admin', 'baker'),
    validateParams(ingredientIdSchema),
    validateQuery(stockMovementsQuerySchema),
    asyncHandler(controller.listMovements),
  );
  router.get(
    '/:id',
    requireRole('admin', 'baker'),
    validateParams(ingredientIdSchema),
    asyncHandler(controller.getById),
  );
  router.post(
    '/',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateBody(createIngredientSchema),
    asyncHandler(controller.create),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(updateIngredientSchema),
    asyncHandler(controller.update),
  );
  router.patch(
    '/:id/status',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(ingredientStatusSchema),
    asyncHandler(controller.setStatus),
  );
  router.post(
    '/:id/purchases',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(ingredientPurchaseSchema),
    asyncHandler(controller.recordPurchase),
  );
  router.post(
    '/:id/adjustments',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(ingredientAdjustmentSchema),
    asyncHandler(controller.adjustStock),
  );

  return router;
}

export function createProductStockRouter(
  service: InventoryService = inventoryService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createInventoryController(service);

  router.use(auth);

  router.get(
    '/',
    requireRole('admin', 'baker', 'bakery_cashier'),
    asyncHandler(controller.listProductStock),
  );
  router.post(
    '/:productId/adjustments',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(productIdSchema),
    validateBody(productStockAdjustmentSchema),
    asyncHandler(controller.adjustProductStock),
  );

  return router;
}

export const ingredientsRouter = createIngredientsRouter();
export const productStockRouter = createProductStockRouter();

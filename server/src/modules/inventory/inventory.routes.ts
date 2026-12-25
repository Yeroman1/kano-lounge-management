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
  createInventoryCategorySchema,
  ingredientAdjustmentSchema,
  ingredientIdSchema,
  ingredientPurchaseSchema,
  ingredientStatusSchema,
  inventoryCategoryIdSchema,
  inventoryCategoryStatusSchema,
  listAllMovementsQuerySchema,
  listIngredientsQuerySchema,
  listInventoryCategoriesQuerySchema,
  listReceiptsQuerySchema,
  lowStockQuerySchema,
  movementIdSchema,
  productIdSchema,
  productStockAdjustmentSchema,
  recordInventoryAdjustmentSchema,
  recordReceiptSchema,
  reverseMovementSchema,
  stockMovementsQuerySchema,
  updateIngredientSchema,
  updateInventoryCategorySchema,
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
    '/:id/receipts',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(recordReceiptSchema),
    asyncHandler(controller.recordReceipt),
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

export function createInventoryCategoriesRouter(
  service: InventoryService = inventoryService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createInventoryController(service);

  router.use(auth);

  router.get(
    '/',
    requireRole('admin', 'baker'),
    validateQuery(listInventoryCategoriesQuerySchema),
    asyncHandler(controller.listCategories),
  );
  router.post(
    '/',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateBody(createInventoryCategorySchema),
    asyncHandler(controller.createCategory),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(inventoryCategoryIdSchema),
    validateBody(updateInventoryCategorySchema),
    asyncHandler(controller.updateCategory),
  );
  router.patch(
    '/:id/status',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(inventoryCategoryIdSchema),
    validateBody(inventoryCategoryStatusSchema),
    asyncHandler(controller.setCategoryStatus),
  );

  return router;
}

export function createInventoryRouter(
  service: InventoryService = inventoryService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createInventoryController(service);

  router.use(auth);

  router.get(
    '/summary',
    requireRole('admin'),
    asyncHandler(controller.getSummary),
  );
  router.get(
    '/valuation',
    requireRole('admin'),
    asyncHandler(controller.getValuation),
  );
  router.get(
    '/receipts',
    requireRole('admin'),
    validateQuery(listReceiptsQuerySchema),
    asyncHandler(controller.listReceipts),
  );
  router.get(
    '/low-stock',
    requireRole('admin', 'baker', 'bakery_cashier', 'drinks_cashier'),
    validateQuery(lowStockQuerySchema),
    asyncHandler(controller.listLowStock),
  );
  router.get(
    '/movements',
    requireRole('admin', 'baker'),
    validateQuery(listAllMovementsQuerySchema),
    asyncHandler(controller.listAllMovements),
  );
  router.post(
    '/movements/:id/reverse',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(movementIdSchema),
    validateBody(reverseMovementSchema),
    asyncHandler(controller.reverseMovement),
  );
  router.post(
    '/ingredients/:id/adjustments',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(ingredientIdSchema),
    validateBody(recordInventoryAdjustmentSchema),
    asyncHandler(controller.adjustIngredientStock),
  );
  router.post(
    '/product-stock/:productId/adjustments',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(productIdSchema),
    validateBody(recordInventoryAdjustmentSchema),
    asyncHandler(controller.adjustProductStockDetailed),
  );

  return router;
}

export const ingredientsRouter = createIngredientsRouter();
export const productStockRouter = createProductStockRouter();
export const inventoryCategoriesRouter = createInventoryCategoriesRouter();
export const inventoryRouter = createInventoryRouter();

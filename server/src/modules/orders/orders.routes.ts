import { RequestHandler, Router } from 'express';
import {
  fulfillmentWriteLimiter,
  orderWriteLimiter,
} from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createOrderController } from './orders.controller';
import {
  cancelOrderSchema,
  createOrderSchema,
  departmentQueueQuerySchema,
  departmentStockQuerySchema,
  departmentTransactionsQuerySchema,
  issueFulfillmentSchema,
  listOrdersQuerySchema,
  orderFulfillmentItemParamsSchema,
  orderFulfillmentParamsSchema,
  orderIdSchema,
  updateFulfillmentSchema,
  updateItemStatusSchema,
} from './orders.schemas';
import { OrderService, orderService } from './orders.service';

export function createOrdersRouter(
  service: OrderService = orderService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createOrderController(service);

  router.use(auth);

  router.get(
    '/',
    requireRole('waiter', 'admin'),
    validateQuery(listOrdersQuerySchema),
    asyncHandler(controller.list),
  );
  router.get(
    '/department/queue',
    requireRole('bakery_cashier', 'drinks_cashier', 'admin'),
    validateQuery(departmentQueueQuerySchema),
    asyncHandler(controller.listDepartmentQueue),
  );
  router.get(
    '/department/stock',
    requireRole('bakery_cashier', 'drinks_cashier', 'admin'),
    validateQuery(departmentStockQuerySchema),
    asyncHandler(controller.listDepartmentStock),
  );
  router.get(
    '/department/transactions',
    requireRole('bakery_cashier', 'drinks_cashier', 'admin'),
    validateQuery(departmentTransactionsQuerySchema),
    asyncHandler(controller.listDepartmentTransactions),
  );
  router.post(
    '/',
    requireRole('waiter'),
    orderWriteLimiter,
    validateBody(createOrderSchema),
    asyncHandler(controller.create),
  );
  router.get(
    '/:id',
    requireRole('waiter', 'admin'),
    validateParams(orderIdSchema),
    asyncHandler(controller.getById),
  );
  router.post(
    '/:id/collect',
    requireRole('waiter'),
    orderWriteLimiter,
    validateParams(orderIdSchema),
    asyncHandler(controller.collect),
  );
  router.post(
    '/:id/serve',
    requireRole('waiter'),
    orderWriteLimiter,
    validateParams(orderIdSchema),
    asyncHandler(controller.serve),
  );
  router.post(
    '/:id/cancel',
    requireRole('waiter'),
    orderWriteLimiter,
    validateParams(orderIdSchema),
    validateBody(cancelOrderSchema),
    asyncHandler(controller.cancel),
  );
  router.get(
    '/:id/fulfillments/:department',
    requireRole('bakery_cashier', 'drinks_cashier', 'admin'),
    validateParams(orderFulfillmentParamsSchema),
    asyncHandler(controller.getDepartmentTask),
  );
  router.patch(
    '/:id/fulfillments/:department',
    requireRole('bakery_cashier', 'drinks_cashier'),
    orderWriteLimiter,
    validateParams(orderFulfillmentParamsSchema),
    validateBody(updateFulfillmentSchema),
    asyncHandler(controller.updateFulfillmentStatus),
  );
  router.patch(
    '/:id/fulfillments/:department/items/:itemId',
    requireRole('bakery_cashier', 'drinks_cashier'),
    orderWriteLimiter,
    validateParams(orderFulfillmentItemParamsSchema),
    validateBody(updateItemStatusSchema),
    asyncHandler(controller.updateDepartmentItemStatus),
  );
  router.post(
    '/:id/fulfillments/:department/issues',
    requireRole('bakery_cashier', 'drinks_cashier'),
    fulfillmentWriteLimiter,
    validateParams(orderFulfillmentParamsSchema),
    validateBody(issueFulfillmentSchema),
    asyncHandler(controller.issueDepartmentFulfillment),
  );

  return router;
}

export const ordersRouter = createOrdersRouter();

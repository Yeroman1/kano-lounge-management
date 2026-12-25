import { RequestHandler, Router } from 'express';

import { reportExportLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createReportingController } from './reporting.controller';
import {
  activityReportQuerySchema,
  inventoryLevelsReportQuerySchema,
  inventoryMovementsReportQuerySchema,
  inventoryReceiptsReportQuerySchema,
  ordersReportQuerySchema,
  overviewQuerySchema,
  productsReportQuerySchema,
  productionReportQuerySchema,
  reportExportParamsSchema,
  reportExportQuerySchema,
  salesReportQuerySchema,
  waiterTransactionsReportQuerySchema,
  waitersReportQuerySchema,
} from './reporting.schemas';
import { ReportingService, reportingService } from './reporting.service';

export function createReportingRouter(
  service: ReportingService = reportingService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createReportingController(service);

  router.use(auth);
  router.use(requireRole('admin'));

  router.get(
    '/overview',
    validateQuery(overviewQuerySchema),
    asyncHandler(controller.getOverview),
  );
  router.get(
    '/sales',
    validateQuery(salesReportQuerySchema),
    asyncHandler(controller.getSales),
  );
  router.get(
    '/orders',
    validateQuery(ordersReportQuerySchema),
    asyncHandler(controller.getOrders),
  );
  router.get(
    '/products',
    validateQuery(productsReportQuerySchema),
    asyncHandler(controller.getProducts),
  );
  router.get(
    '/waiters/transactions',
    validateQuery(waiterTransactionsReportQuerySchema),
    asyncHandler(controller.getWaiterTransactions),
  );
  router.get(
    '/waiters',
    validateQuery(waitersReportQuerySchema),
    asyncHandler(controller.getWaiters),
  );
  router.get(
    '/inventory/levels',
    validateQuery(inventoryLevelsReportQuerySchema),
    asyncHandler(controller.getInventoryLevels),
  );
  router.get(
    '/inventory/movements',
    validateQuery(inventoryMovementsReportQuerySchema),
    asyncHandler(controller.getInventoryMovements),
  );
  router.get(
    '/inventory/receipts',
    validateQuery(inventoryReceiptsReportQuerySchema),
    asyncHandler(controller.getInventoryReceipts),
  );
  router.get(
    '/production',
    validateQuery(productionReportQuerySchema),
    asyncHandler(controller.getProduction),
  );
  router.get(
    '/activity',
    validateQuery(activityReportQuerySchema),
    asyncHandler(controller.getActivity),
  );
  router.get(
    '/:report/export',
    reportExportLimiter,
    validateParams(reportExportParamsSchema),
    validateQuery(reportExportQuerySchema),
    asyncHandler(controller.exportReport),
  );

  return router;
}

export const reportingRouter = createReportingRouter();

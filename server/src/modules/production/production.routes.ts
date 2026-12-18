import { RequestHandler, Router } from 'express';
import { productionWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createProductionController } from './production.controller';
import {
  batchIdSchema,
  cancelBatchSchema,
  completeBatchSchema,
  createBatchSchema,
  listBatchesQuerySchema,
  saveConsumptionsSchema,
  updateBatchSchema,
} from './production.schemas';
import { productionService, ProductionService } from './production.service';

export function createProductionBatchesRouter(
  service: ProductionService = productionService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createProductionController(service);

  router.use(auth);

  router.get(
    '/',
    requireRole('admin', 'baker'),
    validateQuery(listBatchesQuerySchema),
    asyncHandler(controller.list),
  );
  router.post(
    '/',
    requireRole('baker'),
    productionWriteLimiter,
    validateBody(createBatchSchema),
    asyncHandler(controller.create),
  );
  router.get(
    '/:id/movements',
    requireRole('admin', 'baker'),
    validateParams(batchIdSchema),
    asyncHandler(controller.listMovements),
  );
  router.post(
    '/:id/start',
    requireRole('baker'),
    productionWriteLimiter,
    validateParams(batchIdSchema),
    asyncHandler(controller.start),
  );
  router.put(
    '/:id/consumptions',
    requireRole('baker'),
    productionWriteLimiter,
    validateParams(batchIdSchema),
    validateBody(saveConsumptionsSchema),
    asyncHandler(controller.saveConsumptions),
  );
  router.post(
    '/:id/complete',
    requireRole('baker'),
    productionWriteLimiter,
    validateParams(batchIdSchema),
    validateBody(completeBatchSchema),
    asyncHandler(controller.complete),
  );
  router.post(
    '/:id/cancel',
    requireRole('baker'),
    productionWriteLimiter,
    validateParams(batchIdSchema),
    validateBody(cancelBatchSchema),
    asyncHandler(controller.cancel),
  );
  router.get(
    '/:id',
    requireRole('admin', 'baker'),
    validateParams(batchIdSchema),
    asyncHandler(controller.getById),
  );
  router.patch(
    '/:id',
    requireRole('baker'),
    productionWriteLimiter,
    validateParams(batchIdSchema),
    validateBody(updateBatchSchema),
    asyncHandler(controller.update),
  );

  return router;
}

export const productionBatchesRouter = createProductionBatchesRouter();

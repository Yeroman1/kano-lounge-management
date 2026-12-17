import express, { RequestHandler, Router } from 'express';
import { env } from '../../config/env';
import { menuWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import {
  createProductSchema,
  listProductsQuerySchema,
  productAvailabilitySchema,
  productIdSchema,
  productStatusSchema,
  updateProductSchema,
} from './products.schemas';
import { createProductsController } from './products.controller';
import { productService, ProductService } from './products.service';

export function createProductsRouter(
  service: ProductService = productService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createProductsController(service);

  router.use(auth);

  router.get(
    '/',
    validateQuery(listProductsQuerySchema),
    asyncHandler(controller.list),
  );
  router.get(
    '/:id/history',
    requireRole('admin'),
    validateParams(productIdSchema),
    asyncHandler(controller.history),
  );
  router.get(
    '/:id',
    validateParams(productIdSchema),
    asyncHandler(controller.getById),
  );
  router.post(
    '/',
    requireRole('admin'),
    menuWriteLimiter,
    validateBody(createProductSchema),
    asyncHandler(controller.create),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    menuWriteLimiter,
    validateParams(productIdSchema),
    validateBody(updateProductSchema),
    asyncHandler(controller.update),
  );
  router.patch(
    '/:id/status',
    requireRole('admin'),
    menuWriteLimiter,
    validateParams(productIdSchema),
    validateBody(productStatusSchema),
    asyncHandler(controller.setStatus),
  );
  router.patch(
    '/:id/availability',
    requireRole('admin'),
    menuWriteLimiter,
    validateParams(productIdSchema),
    validateBody(productAvailabilitySchema),
    asyncHandler(controller.setAvailability),
  );
  router.put(
    '/:id/image',
    requireRole('admin'),
    validateParams(productIdSchema),
    menuWriteLimiter,
    express.raw({
      type: ['image/jpeg', 'image/jpg', 'image/png', 'image/webp'],
      limit: env.PRODUCT_IMAGE_MAX_BYTES,
    }),
    asyncHandler(controller.uploadImage),
  );
  router.delete(
    '/:id/image',
    requireRole('admin'),
    validateParams(productIdSchema),
    menuWriteLimiter,
    asyncHandler(controller.removeImage),
  );

  return router;
}

export const productsRouter = createProductsRouter();

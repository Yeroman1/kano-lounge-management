import { RequestHandler, Router } from 'express';
import { menuWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createCategoriesController } from './categories.controller';
import {
  categoryIdSchema,
  categoryStatusSchema,
  createCategorySchema,
  listCategoriesQuerySchema,
  updateCategorySchema,
} from './categories.schemas';
import { categoryService, CategoryService } from './categories.service';

export function createCategoriesRouter(
  service: CategoryService = categoryService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createCategoriesController(service);

  router.use(auth);

  router.get(
    '/',
    validateQuery(listCategoriesQuerySchema),
    asyncHandler(controller.list),
  );
  router.post(
    '/',
    requireRole('admin'),
    menuWriteLimiter,
    validateBody(createCategorySchema),
    asyncHandler(controller.create),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    menuWriteLimiter,
    validateParams(categoryIdSchema),
    validateBody(updateCategorySchema),
    asyncHandler(controller.update),
  );
  router.patch(
    '/:id/status',
    requireRole('admin'),
    menuWriteLimiter,
    validateParams(categoryIdSchema),
    validateBody(categoryStatusSchema),
    asyncHandler(controller.setStatus),
  );

  return router;
}

export const categoriesRouter = createCategoriesRouter();

import { RequestHandler, Router } from 'express';
import { inventoryWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import {
  validateBody,
  validateParams,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createRecipesController } from './recipes.controller';
import {
  createRecipeSchema,
  createRecipeVersionSchema,
  productIdParamSchema,
  recipeIdSchema,
  recipeVersionIdSchema,
  updateRecipeSchema,
  updateRecipeVersionSchema,
} from './recipes.schemas';
import { recipeService, RecipeService } from './recipes.service';

export function createRecipesRouter(
  service: RecipeService = recipeService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createRecipesController(service);

  router.use(auth);

  router.post(
    '/',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateBody(createRecipeSchema),
    asyncHandler(controller.create),
  );
  router.get(
    '/:id/versions',
    requireRole('admin', 'baker'),
    validateParams(recipeIdSchema),
    asyncHandler(controller.listVersions),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(recipeIdSchema),
    validateBody(updateRecipeSchema),
    asyncHandler(controller.update),
  );
  router.post(
    '/:id/versions',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(recipeIdSchema),
    validateBody(createRecipeVersionSchema),
    asyncHandler(controller.createVersion),
  );

  return router;
}

export function createRecipeVersionsRouter(
  service: RecipeService = recipeService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createRecipesController(service);

  router.use(auth);

  router.get(
    '/:versionId',
    requireRole('admin', 'baker'),
    validateParams(recipeVersionIdSchema),
    asyncHandler(controller.getVersion),
  );
  router.patch(
    '/:versionId',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(recipeVersionIdSchema),
    validateBody(updateRecipeVersionSchema),
    asyncHandler(controller.updateVersion),
  );
  router.post(
    '/:versionId/activate',
    requireRole('admin'),
    inventoryWriteLimiter,
    validateParams(recipeVersionIdSchema),
    asyncHandler(controller.activateVersion),
  );

  return router;
}

export function createProductRecipeRouter(
  service: RecipeService = recipeService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createRecipesController(service);

  router.use(auth);

  router.get(
    '/:id/recipe',
    requireRole('admin', 'baker'),
    validateParams(productIdParamSchema),
    asyncHandler(controller.getByProduct),
  );

  return router;
}

export const recipesRouter = createRecipesRouter();
export const recipeVersionsRouter = createRecipeVersionsRouter();
export const productRecipeRouter = createProductRecipeRouter();

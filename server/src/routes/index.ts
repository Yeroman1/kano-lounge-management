import { Router } from 'express';
import { authRouter } from '../modules/auth/auth.routes';
import { categoriesRouter } from '../modules/menu/categories.routes';
import { productsRouter } from '../modules/menu/products.routes';
import { employeesRouter } from '../modules/employees/employees.routes';
import { healthRouter } from '../modules/health/health.routes';
import {
  ingredientsRouter,
  inventoryCategoriesRouter,
  inventoryRouter,
  productStockRouter,
} from '../modules/inventory/inventory.routes';
import { ledgerRouter } from '../modules/ledger/ledger.routes';
import { ordersRouter } from '../modules/orders/orders.routes';
import { productionBatchesRouter } from '../modules/production/production.routes';
import { reportingRouter } from '../modules/reports/reporting.routes';
import {
  productRecipeRouter,
  recipesRouter,
  recipeVersionsRouter,
} from '../modules/recipes/recipes.routes';

export const apiV1Router = Router();

apiV1Router.use('/health', healthRouter);
apiV1Router.use('/me', authRouter);
apiV1Router.use('/employees', employeesRouter);
apiV1Router.use('/categories', categoriesRouter);
apiV1Router.use('/products', productsRouter);
apiV1Router.use('/products', productRecipeRouter);
apiV1Router.use('/ingredients', ingredientsRouter);
apiV1Router.use('/product-stock', productStockRouter);
apiV1Router.use('/inventory/categories', inventoryCategoriesRouter);
apiV1Router.use('/inventory', inventoryRouter);
apiV1Router.use('/recipes', recipesRouter);
apiV1Router.use('/recipe-versions', recipeVersionsRouter);
apiV1Router.use('/production/batches', productionBatchesRouter);
apiV1Router.use('/orders', ordersRouter);
apiV1Router.use('/waiter-accounts', ledgerRouter);
apiV1Router.use('/reports', reportingRouter);

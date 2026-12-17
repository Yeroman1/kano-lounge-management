import { Router } from 'express';
import { authRouter } from '../modules/auth/auth.routes';
import { categoriesRouter } from '../modules/menu/categories.routes';
import { productsRouter } from '../modules/menu/products.routes';
import { employeesRouter } from '../modules/employees/employees.routes';
import { healthRouter } from '../modules/health/health.routes';

export const apiV1Router = Router();

apiV1Router.use('/health', healthRouter);
apiV1Router.use('/me', authRouter);
apiV1Router.use('/employees', employeesRouter);
apiV1Router.use('/categories', categoriesRouter);
apiV1Router.use('/products', productsRouter);

import { Router } from 'express';
import { authRouter } from '../modules/auth/auth.routes';
import { employeesRouter } from '../modules/employees/employees.routes';
import { healthRouter } from '../modules/health/health.routes';

export const apiV1Router = Router();

apiV1Router.use('/health', healthRouter);
apiV1Router.use('/me', authRouter);
apiV1Router.use('/employees', employeesRouter);

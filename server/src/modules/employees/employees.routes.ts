import { RequestHandler, Router } from 'express';
import { employeeWriteLimiter } from '../../middleware/rateLimiters';
import { requireRole } from '../../middleware/requireRole';
import { validateBody, validateParams } from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createEmployeesController } from './employees.controller';
import {
  employeeIdSchema,
  updateEmployeeSchema,
  updateRoleSchema,
  updateStatusSchema,
} from './employees.schemas';
import { employeeService, EmployeeService } from './employees.service';

export function createEmployeesRouter(
  service: EmployeeService = employeeService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createEmployeesController(service);

  router.use(auth);

  router.get('/', requireRole('admin'), asyncHandler(controller.list));
  router.get(
    '/:id',
    requireRole('admin'),
    validateParams(employeeIdSchema),
    asyncHandler(controller.getById),
  );
  router.patch(
    '/:id',
    requireRole('admin'),
    employeeWriteLimiter,
    validateParams(employeeIdSchema),
    validateBody(updateEmployeeSchema),
    asyncHandler(controller.update),
  );
  router.patch(
    '/:id/role',
    requireRole('admin'),
    employeeWriteLimiter,
    validateParams(employeeIdSchema),
    validateBody(updateRoleSchema),
    asyncHandler(controller.changeRole),
  );
  router.patch(
    '/:id/status',
    requireRole('admin'),
    employeeWriteLimiter,
    validateParams(employeeIdSchema),
    validateBody(updateStatusSchema),
    asyncHandler(controller.setStatus),
  );

  return router;
}

export const employeesRouter = createEmployeesRouter();

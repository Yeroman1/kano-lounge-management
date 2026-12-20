import { RequestHandler, Router } from 'express';

import { requireRole } from '../../middleware/requireRole';
import {
  validateParams,
  validateQuery,
} from '../../middleware/validateRequest';
import { asyncHandler } from '../../utils/appError';
import { authenticate } from '../auth/auth.middleware';
import { createLedgerController } from './ledger.controller';
import {
  ledgerTransactionsQuerySchema,
  waiterAccountListQuerySchema,
  waiterAccountParamsSchema,
} from './ledger.schemas';
import { LedgerService, ledgerService } from './ledger.service';

export function createLedgerRouter(
  service: LedgerService = ledgerService,
  auth: RequestHandler = authenticate,
): Router {
  const router = Router();
  const controller = createLedgerController(service);

  router.use(auth);

  router.get(
    '/me',
    requireRole('waiter'),
    asyncHandler(controller.getMyAccount),
  );
  router.get(
    '/me/transactions',
    requireRole('waiter'),
    validateQuery(ledgerTransactionsQuerySchema),
    asyncHandler(controller.getMyTransactions),
  );
  router.get(
    '/',
    requireRole('admin'),
    validateQuery(waiterAccountListQuerySchema),
    asyncHandler(controller.listAccounts),
  );
  router.get(
    '/:waiterId',
    requireRole('admin'),
    validateParams(waiterAccountParamsSchema),
    asyncHandler(controller.getAccount),
  );
  router.get(
    '/:waiterId/transactions',
    requireRole('admin'),
    validateParams(waiterAccountParamsSchema),
    validateQuery(ledgerTransactionsQuerySchema),
    asyncHandler(controller.listTransactionsForWaiter),
  );

  return router;
}

export const ledgerRouter = createLedgerRouter();

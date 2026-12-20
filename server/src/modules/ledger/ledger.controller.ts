import { Request, Response } from 'express';

import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  LedgerTransactionsQuery,
  WaiterAccountListQuery,
} from './ledger.schemas';
import { LedgerService } from './ledger.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function waiterIdFrom(req: Request): string {
  const value = req.params.waiterId;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(
      400,
      'VALIDATION_ERROR',
      'A valid waiter account id is required.',
    );
  }
  return value;
}

export interface LedgerController {
  getMyAccount(req: Request, res: Response): Promise<void>;
  getMyTransactions(req: Request, res: Response): Promise<void>;
  listAccounts(req: Request, res: Response): Promise<void>;
  getAccount(req: Request, res: Response): Promise<void>;
  listTransactionsForWaiter(req: Request, res: Response): Promise<void>;
}

export function createLedgerController(
  service: LedgerService,
): LedgerController {
  return {
    async getMyAccount(req, res) {
      const result = await service.getMyAccount(actorFrom(req));
      res.status(200).json(result);
    },

    async getMyTransactions(req, res) {
      const result = await service.getMyTransactions(
        actorFrom(req),
        req.query as unknown as LedgerTransactionsQuery,
      );
      res.status(200).json(result);
    },

    async listAccounts(req, res) {
      const result = await service.listAccounts(
        actorFrom(req),
        req.query as unknown as WaiterAccountListQuery,
      );
      res.status(200).json(result);
    },

    async getAccount(req, res) {
      const result = await service.getAccount(
        waiterIdFrom(req),
        actorFrom(req),
      );
      res.status(200).json(result);
    },

    async listTransactionsForWaiter(req, res) {
      const result = await service.listTransactionsForWaiter(
        waiterIdFrom(req),
        actorFrom(req),
        req.query as unknown as LedgerTransactionsQuery,
      );
      res.status(200).json(result);
    },
  };
}

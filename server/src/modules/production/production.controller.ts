import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CancelBatchBody,
  CompleteBatchBody,
  CreateBatchBody,
  ListBatchesQuery,
  SaveConsumptionsBody,
  UpdateBatchBody,
} from './production.schemas';
import { ProductionService } from './production.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function idFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid batch id is required.');
  }
  return value;
}

export interface ProductionController {
  list(req: Request, res: Response): Promise<void>;
  getById(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  start(req: Request, res: Response): Promise<void>;
  saveConsumptions(req: Request, res: Response): Promise<void>;
  complete(req: Request, res: Response): Promise<void>;
  cancel(req: Request, res: Response): Promise<void>;
  listMovements(req: Request, res: Response): Promise<void>;
}

export function createProductionController(
  service: ProductionService,
): ProductionController {
  return {
    async list(req, res) {
      const result = await service.list(
        actorFrom(req),
        req.query as unknown as ListBatchesQuery,
      );
      res.status(200).json(result);
    },

    async getById(req, res) {
      const batch = await service.getById(idFrom(req), actorFrom(req));
      res.status(200).json({ batch });
    },

    async create(req, res) {
      const batch = await service.create(
        req.body as CreateBatchBody,
        actorFrom(req),
      );
      res.status(201).json({ batch });
    },

    async update(req, res) {
      const batch = await service.update(
        idFrom(req),
        req.body as UpdateBatchBody,
        actorFrom(req),
      );
      res.status(200).json({ batch });
    },

    async start(req, res) {
      const batch = await service.start(idFrom(req), actorFrom(req));
      res.status(200).json({ batch });
    },

    async saveConsumptions(req, res) {
      const batch = await service.saveConsumptions(
        idFrom(req),
        req.body as SaveConsumptionsBody,
        actorFrom(req),
      );
      res.status(200).json({ batch });
    },

    async complete(req, res) {
      const batch = await service.complete(
        idFrom(req),
        req.body as CompleteBatchBody,
        actorFrom(req),
      );
      res.status(200).json({ batch });
    },

    async cancel(req, res) {
      const batch = await service.cancel(
        idFrom(req),
        req.body as CancelBatchBody,
        actorFrom(req),
      );
      res.status(200).json({ batch });
    },

    async listMovements(req, res) {
      const movements = await service.listMovements(
        idFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ movements });
    },
  };
}

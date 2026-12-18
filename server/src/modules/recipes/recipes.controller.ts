import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CreateRecipeBody,
  CreateRecipeVersionBody,
  UpdateRecipeBody,
  UpdateRecipeVersionBody,
} from './recipes.schemas';
import { RecipeService } from './recipes.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function idFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid id is required.');
  }
  return value;
}

function versionIdFrom(req: Request): string {
  const value = req.params.versionId;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid version id is required.');
  }
  return value;
}

export interface RecipesController {
  getByProduct(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  listVersions(req: Request, res: Response): Promise<void>;
  getVersion(req: Request, res: Response): Promise<void>;
  createVersion(req: Request, res: Response): Promise<void>;
  updateVersion(req: Request, res: Response): Promise<void>;
  activateVersion(req: Request, res: Response): Promise<void>;
}

export function createRecipesController(
  service: RecipeService,
): RecipesController {
  return {
    async getByProduct(req, res) {
      const recipe = await service.getByProduct(idFrom(req), actorFrom(req));
      res.status(200).json({ recipe });
    },

    async create(req, res) {
      const recipe = await service.create(
        req.body as CreateRecipeBody,
        actorFrom(req),
      );
      res.status(201).json({ recipe });
    },

    async update(req, res) {
      const recipe = await service.update(
        idFrom(req),
        req.body as UpdateRecipeBody,
        actorFrom(req),
      );
      res.status(200).json({ recipe });
    },

    async listVersions(req, res) {
      const versions = await service.listVersions(
        idFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ versions });
    },

    async getVersion(req, res) {
      const version = await service.getVersion(
        versionIdFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ version });
    },

    async createVersion(req, res) {
      const version = await service.createVersion(
        idFrom(req),
        req.body as CreateRecipeVersionBody,
        actorFrom(req),
      );
      res.status(201).json({ version });
    },

    async updateVersion(req, res) {
      const version = await service.updateVersion(
        versionIdFrom(req),
        req.body as UpdateRecipeVersionBody,
        actorFrom(req),
      );
      res.status(200).json({ version });
    },

    async activateVersion(req, res) {
      const version = await service.activateVersion(
        versionIdFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ version });
    },
  };
}

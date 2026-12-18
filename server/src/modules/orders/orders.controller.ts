import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  CancelOrderBody,
  CreateOrderBody,
  DepartmentQueueQuery,
  DepartmentStockQuery,
  DepartmentTransactionsQuery,
  IssueFulfillmentBody,
  ListOrdersQuery,
  UpdateFulfillmentBody,
  UpdateItemStatusBody,
} from './orders.schemas';
import { OrderService } from './orders.service';
import { OrderDepartment } from './orders.types';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function idFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid order id is required.');
  }
  return value;
}

function departmentFrom(req: Request): OrderDepartment {
  const value = req.params.department;
  if (value !== 'bakery' && value !== 'drinks') {
    throw new AppError(
      400,
      'VALIDATION_ERROR',
      'A valid department is required.',
    );
  }
  return value;
}

function itemIdFrom(req: Request): string {
  const value = req.params.itemId;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(
      400,
      'VALIDATION_ERROR',
      'A valid order item id is required.',
    );
  }
  return value;
}

export interface OrderController {
  list(req: Request, res: Response): Promise<void>;
  listDepartmentQueue(req: Request, res: Response): Promise<void>;
  listDepartmentStock(req: Request, res: Response): Promise<void>;
  listDepartmentTransactions(req: Request, res: Response): Promise<void>;
  getById(req: Request, res: Response): Promise<void>;
  getDepartmentTask(req: Request, res: Response): Promise<void>;
  create(req: Request, res: Response): Promise<void>;
  collect(req: Request, res: Response): Promise<void>;
  serve(req: Request, res: Response): Promise<void>;
  cancel(req: Request, res: Response): Promise<void>;
  updateFulfillmentStatus(req: Request, res: Response): Promise<void>;
  updateDepartmentItemStatus(req: Request, res: Response): Promise<void>;
  issueDepartmentFulfillment(req: Request, res: Response): Promise<void>;
}

export function createOrderController(service: OrderService): OrderController {
  return {
    async list(req, res) {
      const result = await service.list(
        actorFrom(req),
        req.query as unknown as ListOrdersQuery,
      );
      res.status(200).json(result);
    },

    async listDepartmentQueue(req, res) {
      const result = await service.listDepartmentQueue(
        actorFrom(req),
        req.query as unknown as DepartmentQueueQuery,
      );
      res.status(200).json(result);
    },

    async listDepartmentStock(req, res) {
      const stock = await service.listDepartmentStock(
        actorFrom(req),
        req.query as unknown as DepartmentStockQuery,
      );
      res.status(200).json({ stock });
    },

    async listDepartmentTransactions(req, res) {
      const result = await service.listDepartmentTransactions(
        actorFrom(req),
        req.query as unknown as DepartmentTransactionsQuery,
      );
      res.status(200).json(result);
    },

    async getById(req, res) {
      const order = await service.getById(idFrom(req), actorFrom(req));
      res.status(200).json({ order });
    },

    async getDepartmentTask(req, res) {
      const task = await service.getDepartmentTask(
        idFrom(req),
        departmentFrom(req),
        actorFrom(req),
      );
      res.status(200).json({ task });
    },

    async create(req, res) {
      const result = await service.create(
        req.body as CreateOrderBody,
        actorFrom(req),
      );
      res.status(result.created ? 201 : 200).json({ order: result.order });
    },

    async collect(req, res) {
      const order = await service.collect(idFrom(req), actorFrom(req));
      res.status(200).json({ order });
    },

    async serve(req, res) {
      const order = await service.serve(idFrom(req), actorFrom(req));
      res.status(200).json({ order });
    },

    async cancel(req, res) {
      const order = await service.cancel(
        idFrom(req),
        req.body as CancelOrderBody,
        actorFrom(req),
      );
      res.status(200).json({ order });
    },

    async updateFulfillmentStatus(req, res) {
      const task = await service.updateFulfillmentStatus(
        idFrom(req),
        departmentFrom(req),
        req.body as UpdateFulfillmentBody,
        actorFrom(req),
      );
      res.status(200).json({ task });
    },

    async updateDepartmentItemStatus(req, res) {
      const task = await service.updateDepartmentItemStatus(
        idFrom(req),
        departmentFrom(req),
        itemIdFrom(req),
        req.body as UpdateItemStatusBody,
        actorFrom(req),
      );
      res.status(200).json({ task });
    },

    async issueDepartmentFulfillment(req, res) {
      const result = await service.issueDepartmentFulfillment(
        idFrom(req),
        departmentFrom(req),
        req.body as IssueFulfillmentBody,
        actorFrom(req),
      );
      res.status(200).json(result);
    },
  };
}

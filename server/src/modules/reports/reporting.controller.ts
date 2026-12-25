import { Request, Response } from 'express';

import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  ActivityReportQuery,
  InventoryLevelsReportQuery,
  InventoryMovementsReportQuery,
  InventoryReceiptsReportQuery,
  OrdersReportQuery,
  OverviewQuery,
  ProductsReportQuery,
  ProductionReportQuery,
  ReportExportParams,
  ReportExportQuery,
  SalesReportQuery,
  WaiterTransactionsReportQuery,
  WaitersReportQuery,
} from './reporting.schemas';
import { ReportingService } from './reporting.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

export interface ReportingController {
  getOverview(req: Request, res: Response): Promise<void>;
  getSales(req: Request, res: Response): Promise<void>;
  getOrders(req: Request, res: Response): Promise<void>;
  getProducts(req: Request, res: Response): Promise<void>;
  getWaiters(req: Request, res: Response): Promise<void>;
  getWaiterTransactions(req: Request, res: Response): Promise<void>;
  getInventoryLevels(req: Request, res: Response): Promise<void>;
  getInventoryMovements(req: Request, res: Response): Promise<void>;
  getInventoryReceipts(req: Request, res: Response): Promise<void>;
  getProduction(req: Request, res: Response): Promise<void>;
  getActivity(req: Request, res: Response): Promise<void>;
  exportReport(req: Request, res: Response): Promise<void>;
}

export function createReportingController(
  service: ReportingService,
): ReportingController {
  return {
    async getOverview(req, res) {
      const result = await service.getOverview(
        actorFrom(req),
        req.query as unknown as OverviewQuery,
      );
      res.status(200).json(result);
    },

    async getSales(req, res) {
      const result = await service.getSales(
        actorFrom(req),
        req.query as unknown as SalesReportQuery,
      );
      res.status(200).json(result);
    },

    async getOrders(req, res) {
      const result = await service.getOrders(
        actorFrom(req),
        req.query as unknown as OrdersReportQuery,
      );
      res.status(200).json(result);
    },

    async getProducts(req, res) {
      const result = await service.getProducts(
        actorFrom(req),
        req.query as unknown as ProductsReportQuery,
      );
      res.status(200).json(result);
    },

    async getWaiters(req, res) {
      const result = await service.getWaiters(
        actorFrom(req),
        req.query as unknown as WaitersReportQuery,
      );
      res.status(200).json(result);
    },

    async getWaiterTransactions(req, res) {
      const result = await service.getWaiterTransactions(
        actorFrom(req),
        req.query as unknown as WaiterTransactionsReportQuery,
      );
      res.status(200).json(result);
    },

    async getInventoryLevels(req, res) {
      const result = await service.getInventoryLevels(
        actorFrom(req),
        req.query as unknown as InventoryLevelsReportQuery,
      );
      res.status(200).json(result);
    },

    async getInventoryMovements(req, res) {
      const result = await service.getInventoryMovements(
        actorFrom(req),
        req.query as unknown as InventoryMovementsReportQuery,
      );
      res.status(200).json(result);
    },

    async getInventoryReceipts(req, res) {
      const result = await service.getInventoryReceipts(
        actorFrom(req),
        req.query as unknown as InventoryReceiptsReportQuery,
      );
      res.status(200).json(result);
    },

    async getProduction(req, res) {
      const result = await service.getProduction(
        actorFrom(req),
        req.query as unknown as ProductionReportQuery,
      );
      res.status(200).json(result);
    },

    async getActivity(req, res) {
      const result = await service.getActivity(
        actorFrom(req),
        req.query as unknown as ActivityReportQuery,
      );
      res.status(200).json(result);
    },

    async exportReport(req, res) {
      const params = req.params as unknown as ReportExportParams;
      const query = req.query as unknown as ReportExportQuery;
      const result = await service.exportReport(
        actorFrom(req),
        params.report,
        query,
      );
      res.setHeader('Content-Type', result.contentType);
      res.setHeader(
        'Content-Disposition',
        `attachment; filename="${result.filename}"`,
      );
      res.setHeader('Cache-Control', 'no-store');
      res.setHeader('X-Report-Format', result.format);
      res.setHeader('X-Report-Row-Count', String(result.document.rows.length));
      res.setHeader('X-Report-Truncated', String(result.document.truncated));
      res.status(200).send(result.buffer);
    },
  };
}

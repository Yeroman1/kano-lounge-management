import { Request, Response } from 'express';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import {
  UpdateEmployeeBody,
  UpdateRoleBody,
  UpdateStatusBody,
} from './employees.schemas';
import { EmployeeService } from './employees.service';

function actorFrom(req: Request): AuthContext {
  if (!req.auth) {
    throw new AppError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return req.auth;
}

function employeeIdFrom(req: Request): string {
  const value = req.params.id;
  if (typeof value !== 'string' || value.length === 0) {
    throw new AppError(400, 'VALIDATION_ERROR', 'A valid employee id is required.');
  }
  return value;
}

export interface EmployeesController {
  list(req: Request, res: Response): Promise<void>;
  getById(req: Request, res: Response): Promise<void>;
  update(req: Request, res: Response): Promise<void>;
  changeRole(req: Request, res: Response): Promise<void>;
  setStatus(req: Request, res: Response): Promise<void>;
}

export function createEmployeesController(service: EmployeeService): EmployeesController {
  return {
    async list(_req, res) {
      const employees = await service.list();
      res.status(200).json({ employees });
    },

    async getById(req, res) {
      const employee = await service.getById(employeeIdFrom(req));
      res.status(200).json({ employee });
    },

    async update(req, res) {
      const body = req.body as UpdateEmployeeBody;
      const employee = await service.updateProfile(
        employeeIdFrom(req),
        { fullName: body.fullName, phone: body.phone },
        actorFrom(req),
      );
      res.status(200).json({ employee });
    },

    async changeRole(req, res) {
      const body = req.body as UpdateRoleBody;
      const employee = await service.changeRole(
        employeeIdFrom(req),
        body.role,
        actorFrom(req),
      );
      res.status(200).json({ employee });
    },

    async setStatus(req, res) {
      const body = req.body as UpdateStatusBody;
      const employee = await service.setStatus(
        employeeIdFrom(req),
        body.isActive,
        actorFrom(req),
      );
      res.status(200).json({ employee });
    },
  };
}

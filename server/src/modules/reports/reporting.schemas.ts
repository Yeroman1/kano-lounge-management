import { z } from 'zod';

import {
  REPORT_PRESETS,
  ReportRangeInput,
  resolveReportDateRange,
} from './reporting.dates';

export const REPORT_KEYS = [
  'sales',
  'orders',
  'products',
  'waiters',
  'waiter-transactions',
  'inventory-levels',
  'inventory-movements',
  'inventory-receipts',
  'production',
  'activity',
] as const;

export type ReportKey = (typeof REPORT_KEYS)[number];

export const REPORT_EXPORT_FORMATS = ['csv', 'pdf'] as const;
export type ReportExportFormat = (typeof REPORT_EXPORT_FORMATS)[number];

const uuid = z.string().uuid();
const search = z.string().trim().max(100).optional();
const department = z.enum(['bakery', 'drinks']).optional();
const page = z.coerce.number().int().min(1).optional().default(1);
const pageSize = z.coerce
  .number()
  .int()
  .min(1)
  .max(100)
  .optional()
  .default(20);

const rangeShape = {
  preset: z.enum(REPORT_PRESETS).optional(),
  from: z.string().trim().optional(),
  to: z.string().trim().optional(),
};

function refineRange(
  value: ReportRangeInput,
  ctx: z.RefinementCtx,
): void {
  try {
    resolveReportDateRange(value);
  } catch (error) {
    ctx.addIssue({
      code: z.ZodIssueCode.custom,
      message:
        error instanceof Error ? error.message : 'The report date range is invalid.',
      path: ['range'],
    });
  }
}

const rangeOnlyQuerySchema = z
  .object({ ...rangeShape })
  .strict()
  .superRefine(refineRange);

export const overviewQuerySchema = rangeOnlyQuerySchema;

export const salesReportQuerySchema = z
  .object({
    ...rangeShape,
    granularity: z.enum(['day', 'week', 'month']).optional().default('day'),
    department,
    categoryId: uuid.optional(),
    productId: uuid.optional(),
    waiterId: uuid.optional(),
    employeeId: uuid.optional(),
  })
  .strict()
  .superRefine(refineRange);

export const ordersReportQuerySchema = z
  .object({
    ...rangeShape,
    status: z
      .enum(['open', 'in_progress', 'ready', 'collected', 'served', 'cancelled'])
      .optional(),
    department,
    waiterId: uuid.optional(),
    employeeId: uuid.optional(),
    search,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const productsReportQuerySchema = z
  .object({
    ...rangeShape,
    department,
    categoryId: uuid.optional(),
    productId: uuid.optional(),
    waiterId: uuid.optional(),
    employeeId: uuid.optional(),
    search,
    sort: z
      .enum(['sales_desc', 'sales_asc', 'quantity_desc', 'quantity_asc'])
      .optional()
      .default('sales_desc'),
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

const includeInactive = z
  .enum(['true', 'false'])
  .optional()
  .default('true')
  .transform((value) => value === 'true');

export const waitersReportQuerySchema = z
  .object({
    ...rangeShape,
    department,
    search,
    includeInactive,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const waiterTransactionsReportQuerySchema = z
  .object({
    ...rangeShape,
    waiterId: uuid.optional(),
    department,
    entryType: z
      .enum([
        'debit_issuance',
        'credit_settlement',
        'adjustment_debit',
        'adjustment_credit',
        'reversal',
      ])
      .optional(),
    employeeId: uuid.optional(),
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const inventoryLevelsReportQuerySchema = z
  .object({
    department,
    itemType: z.enum(['ingredient', 'product']).optional(),
    stockStatus: z.enum(['all', 'low', 'out']).optional().default('all'),
    categoryId: uuid.optional(),
    search,
    page,
    pageSize,
  })
  .strict();

export const inventoryMovementsReportQuerySchema = z
  .object({
    ...rangeShape,
    department,
    itemType: z.enum(['ingredient', 'product']).optional(),
    movementType: z
      .enum([
        'purchase_in',
        'production_in',
        'ingredient_consume',
        'sale_issue',
        'wastage',
        'adjustment',
        'reversal',
      ])
      .optional(),
    ingredientId: uuid.optional(),
    productId: uuid.optional(),
    employeeId: uuid.optional(),
    search,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const inventoryReceiptsReportQuerySchema = z
  .object({
    ...rangeShape,
    department,
    ingredientId: uuid.optional(),
    employeeId: uuid.optional(),
    search,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const productionReportQuerySchema = z
  .object({
    ...rangeShape,
    productId: uuid.optional(),
    bakerId: uuid.optional(),
    status: z
      .enum(['draft', 'in_progress', 'completed', 'cancelled'])
      .optional(),
    search,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const activityReportQuerySchema = z
  .object({
    ...rangeShape,
    actorId: uuid.optional(),
    action: z.string().trim().max(100).optional(),
    entityType: z.string().trim().max(100).optional(),
    search,
    page,
    pageSize,
  })
  .strict()
  .superRefine(refineRange);

export const reportExportParamsSchema = z.object({
  report: z.enum(REPORT_KEYS),
});

export const reportExportQuerySchema = z
  .object({
    format: z.enum(REPORT_EXPORT_FORMATS).optional().default('csv'),
    ...rangeShape,
    granularity: z.enum(['day', 'week', 'month']).optional(),
    department,
    categoryId: uuid.optional(),
    productId: uuid.optional(),
    waiterId: uuid.optional(),
    employeeId: uuid.optional(),
    bakerId: uuid.optional(),
    actorId: uuid.optional(),
    ingredientId: uuid.optional(),
    status: z
      .enum([
        'open',
        'in_progress',
        'ready',
        'collected',
        'served',
        'cancelled',
        'draft',
        'completed',
      ])
      .optional(),
    sort: z
      .enum(['sales_desc', 'sales_asc', 'quantity_desc', 'quantity_asc'])
      .optional(),
    includeInactive: includeInactive.optional(),
    entryType: z
      .enum([
        'debit_issuance',
        'credit_settlement',
        'adjustment_debit',
        'adjustment_credit',
        'reversal',
      ])
      .optional(),
    itemType: z.enum(['ingredient', 'product']).optional(),
    stockStatus: z.enum(['all', 'low', 'out']).optional(),
    movementType: z
      .enum([
        'purchase_in',
        'production_in',
        'ingredient_consume',
        'sale_issue',
        'wastage',
        'adjustment',
        'reversal',
      ])
      .optional(),
    action: z.string().trim().max(100).optional(),
    entityType: z.string().trim().max(100).optional(),
    search,
  })
  .strict()
  .superRefine(refineRange);

export type OverviewQuery = z.infer<typeof overviewQuerySchema>;
export type SalesReportQuery = z.infer<typeof salesReportQuerySchema>;
export type OrdersReportQuery = z.infer<typeof ordersReportQuerySchema>;
export type ProductsReportQuery = z.infer<typeof productsReportQuerySchema>;
export type WaitersReportQuery = z.infer<typeof waitersReportQuerySchema>;
export type WaiterTransactionsReportQuery = z.infer<
  typeof waiterTransactionsReportQuerySchema
>;
export type InventoryLevelsReportQuery = z.infer<
  typeof inventoryLevelsReportQuerySchema
>;
export type InventoryMovementsReportQuery = z.infer<
  typeof inventoryMovementsReportQuerySchema
>;
export type InventoryReceiptsReportQuery = z.infer<
  typeof inventoryReceiptsReportQuerySchema
>;
export type ProductionReportQuery = z.infer<
  typeof productionReportQuerySchema
>;
export type ActivityReportQuery = z.infer<typeof activityReportQuerySchema>;
export type ReportExportParams = z.infer<typeof reportExportParamsSchema>;
export type ReportExportQuery = z.infer<typeof reportExportQuerySchema>;

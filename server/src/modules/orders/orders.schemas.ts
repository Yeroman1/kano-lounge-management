import { z } from 'zod';

const optionalTextSchema = (max: number) =>
  z.preprocess(
    (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
    z.string().trim().max(max).nullable().optional(),
  );

const quantitySchema = z
  .number()
  .finite()
  .positive()
  .max(999.999)
  .refine(
    (value) => Math.abs(value * 1000 - Math.round(value * 1000)) < 1e-6,
    'Quantity must have at most 3 decimal places.',
  );

const orderItemSchema = z
  .object({
    productId: z.string().uuid(),
    quantity: quantitySchema,
    itemNote: optionalTextSchema(500),
  })
  .strict();

export const createOrderSchema = z
  .object({
    idempotencyKey: z.string().trim().min(8).max(128),
    tableReference: optionalTextSchema(100),
    notes: optionalTextSchema(1000),
    items: z.array(orderItemSchema).min(1).max(50),
  })
  .strict()
  .refine(
    (value) =>
      new Set(value.items.map((item) => item.productId)).size ===
      value.items.length,
    {
      message: 'Duplicate products are not allowed in one order.',
      path: ['items'],
    },
  );

export const orderIdSchema = z.object({
  id: z.string().uuid(),
});

export const departmentSchema = z.enum(['bakery', 'drinks']);

export const fulfillmentStatusSchema = z.enum(['preparing', 'ready']);

export const itemPreparationStatusSchema = z.enum(['preparing', 'ready']);

export const orderFulfillmentParamsSchema = z.object({
  id: z.string().uuid(),
  department: departmentSchema,
});

export const orderFulfillmentItemParamsSchema = z.object({
  id: z.string().uuid(),
  department: departmentSchema,
  itemId: z.string().uuid(),
});

export const updateFulfillmentSchema = z
  .object({
    status: fulfillmentStatusSchema,
  })
  .strict();

export const updateItemStatusSchema = z
  .object({
    status: itemPreparationStatusSchema,
  })
  .strict();

export const departmentQueueQuerySchema = z
  .object({
    department: departmentSchema.optional(),
    status: z.enum(['pending', 'preparing', 'ready', 'issued']).optional(),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(50).optional().default(20),
  })
  .strict();

export const departmentStockQuerySchema = z
  .object({
    department: departmentSchema.optional(),
  })
  .strict();

const issueItemSchema = z
  .object({
    orderItemId: z.string().uuid(),
    quantity: quantitySchema,
  })
  .strict();

export const issueFulfillmentSchema = z
  .object({
    idempotencyKey: z.string().trim().min(8).max(128),
    items: z.array(issueItemSchema).min(1).max(50),
  })
  .strict()
  .refine(
    (value) =>
      new Set(value.items.map((item) => item.orderItemId)).size ===
      value.items.length,
    {
      message: 'Duplicate order items are not allowed in one issuance.',
      path: ['items'],
    },
  );

export const departmentTransactionsQuerySchema = z
  .object({
    department: departmentSchema.optional(),
    orderId: z.string().uuid().optional(),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(50).optional().default(20),
  })
  .strict();

export const cancelOrderSchema = z
  .object({
    reason: optionalTextSchema(500),
  })
  .strict();

export const orderStatusSchema = z.enum([
  'open',
  'in_progress',
  'ready',
  'collected',
  'served',
  'cancelled',
]);

export const listOrdersQuerySchema = z
  .object({
    view: z.enum(['active', 'history']).optional().default('active'),
    status: orderStatusSchema.optional(),
    search: z.string().trim().max(100).optional(),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(50).optional().default(20),
  })
  .strict();

export type CreateOrderBody = z.infer<typeof createOrderSchema>;
export type ListOrdersQuery = z.infer<typeof listOrdersQuerySchema>;
export type DepartmentQueueQuery = z.infer<typeof departmentQueueQuerySchema>;
export type DepartmentStockQuery = z.infer<typeof departmentStockQuerySchema>;
export type UpdateFulfillmentBody = z.infer<typeof updateFulfillmentSchema>;
export type UpdateItemStatusBody = z.infer<typeof updateItemStatusSchema>;
export type IssueFulfillmentBody = z.infer<typeof issueFulfillmentSchema>;
export type DepartmentTransactionsQuery = z.infer<
  typeof departmentTransactionsQuerySchema
>;
export type CancelOrderBody = z.infer<typeof cancelOrderSchema>;

import { z } from 'zod';

export const productionStatusSchema = z.enum([
  'draft',
  'in_progress',
  'completed',
  'cancelled',
]);

const quantitySchema = z
  .number()
  .finite()
  .min(0)
  .max(9_999_999_999.999)
  .refine(
    (value) => Math.abs(value * 1000 - Math.round(value * 1000)) < 1e-6,
    'Quantity must have at most 3 decimal places.',
  );

const positiveQuantitySchema = quantitySchema.refine(
  (value) => value > 0,
  'Quantity must be greater than zero.',
);

const notesSchema = z.preprocess(
  (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
  z.string().trim().max(1000).nullable().optional(),
);

const consumptionItemSchema = z
  .object({
    ingredientId: z.string().uuid(),
    quantityUsed: positiveQuantitySchema,
  })
  .strict();

const consumptionsSchema = z
  .array(consumptionItemSchema)
  .max(100)
  .refine(
    (items) =>
      new Set(items.map((item) => item.ingredientId)).size === items.length,
    'Each ingredient may only appear once.',
  );

export const batchIdSchema = z.object({
  id: z.string().uuid(),
});

export const listBatchesQuerySchema = z
  .object({
    status: productionStatusSchema.optional(),
    productId: z.string().uuid().optional(),
    bakerId: z.string().uuid().optional(),
    from: z.coerce.date().optional(),
    to: z.coerce.date().optional(),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(100).optional().default(20),
  })
  .strict();

export const createBatchSchema = z
  .object({
    productId: z.string().uuid(),
    plannedQuantity: positiveQuantitySchema,
    recipeVersionId: z.string().uuid().nullable().optional(),
    notes: notesSchema,
  })
  .strict();

export const updateBatchSchema = z
  .object({
    plannedQuantity: positiveQuantitySchema.optional(),
    actualQuantity: quantitySchema.optional(),
    wastageQuantity: quantitySchema.optional(),
    recipeVersionId: z.string().uuid().nullable().optional(),
    notes: notesSchema,
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const saveConsumptionsSchema = z
  .object({
    items: consumptionsSchema,
  })
  .strict();

export const completeBatchSchema = z
  .object({
    actualQuantity: positiveQuantitySchema,
    wastageQuantity: quantitySchema.optional().default(0),
    consumptions: consumptionsSchema.optional(),
    notes: notesSchema,
  })
  .strict()
  .refine((value) => value.wastageQuantity <= value.actualQuantity, {
    message: 'Wastage quantity cannot exceed the actual produced quantity.',
    path: ['wastageQuantity'],
  });

export const cancelBatchSchema = z
  .object({
    reason: z.string().trim().max(500).optional(),
  })
  .strict();

export type ListBatchesQuery = z.infer<typeof listBatchesQuerySchema>;
export type CreateBatchBody = z.infer<typeof createBatchSchema>;
export type UpdateBatchBody = z.infer<typeof updateBatchSchema>;
export type SaveConsumptionsBody = z.infer<typeof saveConsumptionsSchema>;
export type CompleteBatchBody = z.infer<typeof completeBatchSchema>;
export type CancelBatchBody = z.infer<typeof cancelBatchSchema>;

import { z } from 'zod';

import { departmentSchema } from './categories.schemas';

const nameSchema = z.string().trim().min(1).max(150);

const optionalTextSchema = z.preprocess(
  (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
  z.string().trim().max(2000).nullable().optional(),
);

const optionalSkuSchema = z.preprocess(
  (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
  z.string().trim().min(1).max(64).nullable().optional(),
);

const unitOfMeasureSchema = z.string().trim().min(1).max(32);

const unitPriceSchema = z
  .number()
  .finite()
  .min(0)
  .max(9_999_999_999.99)
  .refine(
    (value) => Math.abs(value * 100 - Math.round(value * 100)) < 1e-6,
    'Price must have at most 2 decimal places.',
  );

const lowStockThresholdSchema = z
  .number()
  .finite()
  .min(0)
  .max(9_999_999_999.999)
  .refine(
    (value) => Math.abs(value * 1000 - Math.round(value * 1000)) < 1e-6,
    'Low-stock threshold must have at most 3 decimal places.',
  );

export const productIdSchema = z.object({
  id: z.string().uuid(),
});

export const createProductSchema = z
  .object({
    name: nameSchema,
    description: optionalTextSchema,
    categoryId: z.string().uuid(),
    sku: optionalSkuSchema,
    unitPrice: unitPriceSchema,
    unitOfMeasure: unitOfMeasureSchema.optional().default('unit'),
    trackFinishedStock: z.boolean().optional().default(false),
    lowStockThreshold: lowStockThresholdSchema.optional().default(0),
    isActive: z.boolean().optional().default(true),
    isAvailable: z.boolean().optional().default(true),
  })
  .strict();

export const updateProductSchema = z
  .object({
    name: nameSchema.optional(),
    description: optionalTextSchema,
    categoryId: z.string().uuid().optional(),
    sku: optionalSkuSchema,
    unitPrice: unitPriceSchema.optional(),
    unitOfMeasure: unitOfMeasureSchema.optional(),
    trackFinishedStock: z.boolean().optional(),
    lowStockThreshold: lowStockThresholdSchema.optional(),
    isAvailable: z.boolean().optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const productStatusSchema = z
  .object({
    isActive: z.boolean(),
  })
  .strict();

export const productAvailabilitySchema = z
  .object({
    isAvailable: z.boolean(),
  })
  .strict();

const booleanQuerySchema = z
  .enum(['true', 'false'])
  .transform((value) => value === 'true');

export const listProductsQuerySchema = z
  .object({
    search: z.string().trim().max(100).optional(),
    categoryId: z.string().uuid().optional(),
    department: departmentSchema.optional(),
    isActive: booleanQuerySchema.optional(),
    isAvailable: booleanQuerySchema.optional(),
    sortBy: z
      .enum(['name', 'price', 'createdAt', 'updatedAt', 'availability', 'active'])
      .optional()
      .default('name'),
    sortDir: z.enum(['asc', 'desc']).optional().default('asc'),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(100).optional().default(20),
  })
  .strict();

export type CreateProductBody = z.infer<typeof createProductSchema>;
export type UpdateProductBody = z.infer<typeof updateProductSchema>;
export type ProductStatusBody = z.infer<typeof productStatusSchema>;
export type ProductAvailabilityBody = z.infer<typeof productAvailabilitySchema>;
export type ListProductsQuery = z.infer<typeof listProductsQuerySchema>;

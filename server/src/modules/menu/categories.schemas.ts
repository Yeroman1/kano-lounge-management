import { z } from 'zod';

export const departmentSchema = z.enum(['bakery', 'drinks']);

const nameSchema = z.string().trim().min(1).max(120);

const optionalTextSchema = z.preprocess(
  (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
  z.string().trim().max(500).nullable().optional(),
);

export const categoryIdSchema = z.object({
  id: z.string().uuid(),
});

export const createCategorySchema = z
  .object({
    name: nameSchema,
    department: departmentSchema,
    description: optionalTextSchema,
    sortOrder: z.number().int().min(0).max(100000).optional().default(0),
    isActive: z.boolean().optional().default(true),
  })
  .strict();

export const updateCategorySchema = z
  .object({
    name: nameSchema.optional(),
    department: departmentSchema.optional(),
    description: optionalTextSchema,
    sortOrder: z.number().int().min(0).max(100000).optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const categoryStatusSchema = z
  .object({
    isActive: z.boolean(),
  })
  .strict();

const booleanQuerySchema = z
  .enum(['true', 'false'])
  .transform((value) => value === 'true');

export const listCategoriesQuerySchema = z
  .object({
    department: departmentSchema.optional(),
    isActive: booleanQuerySchema.optional(),
  })
  .strict();

export type CreateCategoryBody = z.infer<typeof createCategorySchema>;
export type UpdateCategoryBody = z.infer<typeof updateCategorySchema>;
export type CategoryStatusBody = z.infer<typeof categoryStatusSchema>;
export type ListCategoriesQuery = z.infer<typeof listCategoriesQuerySchema>;
export type Department = z.infer<typeof departmentSchema>;

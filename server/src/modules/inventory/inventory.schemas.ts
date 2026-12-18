import { z } from 'zod';

export const ingredientScopeSchema = z.enum(['bakery', 'drinks', 'shared']);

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

const reasonSchema = z.string().trim().min(1).max(500);

const nameSchema = z.string().trim().min(1).max(150);

const unitOfMeasureSchema = z.string().trim().min(1).max(32);

export const ingredientIdSchema = z.object({
  id: z.string().uuid(),
});

export const productIdSchema = z.object({
  productId: z.string().uuid(),
});

export const createIngredientSchema = z
  .object({
    name: nameSchema,
    departmentScope: ingredientScopeSchema,
    unitOfMeasure: unitOfMeasureSchema,
    lowStockThreshold: quantitySchema.optional().default(0),
    isActive: z.boolean().optional().default(true),
  })
  .strict();

export const updateIngredientSchema = z
  .object({
    name: nameSchema.optional(),
    departmentScope: ingredientScopeSchema.optional(),
    unitOfMeasure: unitOfMeasureSchema.optional(),
    lowStockThreshold: quantitySchema.optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const ingredientStatusSchema = z
  .object({
    isActive: z.boolean(),
  })
  .strict();

const booleanQuerySchema = z
  .enum(['true', 'false'])
  .transform((value) => value === 'true');

export const listIngredientsQuerySchema = z
  .object({
    search: z.string().trim().max(100).optional(),
    scope: ingredientScopeSchema.optional(),
    isActive: booleanQuerySchema.optional(),
    lowStock: booleanQuerySchema.optional(),
  })
  .strict();

export const ingredientPurchaseSchema = z
  .object({
    quantity: positiveQuantitySchema,
    reason: reasonSchema.optional(),
  })
  .strict();

export const ingredientAdjustmentSchema = z
  .object({
    newQuantity: quantitySchema,
    reason: reasonSchema,
  })
  .strict();

export const productStockAdjustmentSchema = z
  .object({
    newQuantity: quantitySchema,
    reason: reasonSchema,
  })
  .strict();

export const stockMovementsQuerySchema = z
  .object({
    limit: z.coerce.number().int().min(1).max(200).optional().default(50),
  })
  .strict();

export type CreateIngredientBody = z.infer<typeof createIngredientSchema>;
export type UpdateIngredientBody = z.infer<typeof updateIngredientSchema>;
export type IngredientStatusBody = z.infer<typeof ingredientStatusSchema>;
export type ListIngredientsQuerySchema = z.infer<
  typeof listIngredientsQuerySchema
>;
export type IngredientPurchaseBody = z.infer<typeof ingredientPurchaseSchema>;
export type IngredientAdjustmentBody = z.infer<
  typeof ingredientAdjustmentSchema
>;
export type ProductStockAdjustmentBody = z.infer<
  typeof productStockAdjustmentSchema
>;
export type StockMovementsQuery = z.infer<typeof stockMovementsQuerySchema>;

import { z } from 'zod';

const quantitySchema = z
  .number()
  .finite()
  .positive()
  .max(9_999_999_999.999)
  .refine(
    (value) => Math.abs(value * 1000 - Math.round(value * 1000)) < 1e-6,
    'Quantity must have at most 3 decimal places.',
  );

const notesSchema = z.preprocess(
  (value) => (typeof value === 'string' && value.trim() === '' ? null : value),
  z.string().trim().max(1000).nullable().optional(),
);

const recipeItemSchema = z
  .object({
    ingredientId: z.string().uuid(),
    quantity: quantitySchema,
  })
  .strict();

const recipeItemsSchema = z
  .array(recipeItemSchema)
  .min(1)
  .max(100)
  .refine(
    (items) =>
      new Set(items.map((item) => item.ingredientId)).size === items.length,
    'Each ingredient may only appear once in a recipe version.',
  );

export const recipeIdSchema = z.object({
  id: z.string().uuid(),
});

export const recipeVersionIdSchema = z.object({
  versionId: z.string().uuid(),
});

export const productIdParamSchema = z.object({
  id: z.string().uuid(),
});

export const createRecipeSchema = z
  .object({
    productId: z.string().uuid(),
    name: z.string().trim().min(1).max(150).optional(),
  })
  .strict();

export const updateRecipeSchema = z
  .object({
    name: z.string().trim().min(1).max(150).optional(),
    isActive: z.boolean().optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const createRecipeVersionSchema = z
  .object({
    notes: notesSchema,
    items: recipeItemsSchema,
  })
  .strict();

export const updateRecipeVersionSchema = z
  .object({
    notes: notesSchema,
    items: recipeItemsSchema,
  })
  .strict();

export type CreateRecipeBody = z.infer<typeof createRecipeSchema>;
export type UpdateRecipeBody = z.infer<typeof updateRecipeSchema>;
export type CreateRecipeVersionBody = z.infer<typeof createRecipeVersionSchema>;
export type UpdateRecipeVersionBody = z.infer<typeof updateRecipeVersionSchema>;
export type RecipeItemInput = z.infer<typeof recipeItemSchema>;

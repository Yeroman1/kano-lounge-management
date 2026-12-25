import { z } from 'zod';

import {
  normalizeInventoryUnit,
  STANDARD_INVENTORY_UNITS,
} from './unitConversion';

export const ingredientScopeSchema = z.enum(['bakery', 'drinks', 'shared']);

export const movementTypeSchema = z.enum([
  'purchase_in',
  'production_in',
  'ingredient_consume',
  'sale_issue',
  'wastage',
  'adjustment',
  'reversal',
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

const moneySchema = z
  .number()
  .finite()
  .min(0)
  .max(9_999_999_999.99)
  .refine(
    (value) => Math.abs(value * 100 - Math.round(value * 100)) < 1e-6,
    'Cost must have at most 2 decimal places.',
  );

const reasonSchema = z.string().trim().min(1).max(500);

const nameSchema = z.string().trim().min(1).max(150);

const optionalTextSchema = (max: number) =>
  z.preprocess(
    (value) =>
      typeof value === 'string' && value.trim() === '' ? null : value,
    z.string().trim().max(max).nullable().optional(),
  );

const idempotencyKeySchema = z.string().trim().min(8).max(128);

const booleanQuerySchema = z
  .enum(['true', 'false'])
  .transform((value) => value === 'true');

const ingredientUnitSchema = z
  .string()
  .trim()
  .min(1)
  .max(32)
  .transform((value, ctx) => {
    try {
      const normalized = normalizeInventoryUnit(value);
      if (
        !STANDARD_INVENTORY_UNITS.includes(
          normalized as (typeof STANDARD_INVENTORY_UNITS)[number],
        )
      ) {
        ctx.addIssue({
          code: 'custom',
          message:
            'Use one of: kg, g, L, ml, piece, pack, or bottle.',
        });
        return z.NEVER;
      }
      return normalized;
    } catch {
      ctx.addIssue({
        code: 'custom',
        message: 'Unit of measure cannot be empty.',
      });
      return z.NEVER;
    }
  });

const inputUnitSchema = z
  .string()
  .trim()
  .min(1)
  .max(32)
  .transform((value, ctx) => {
    try {
      return normalizeInventoryUnit(value);
    } catch {
      ctx.addIssue({
        code: 'custom',
        message: 'Unit of measure cannot be empty.',
      });
      return z.NEVER;
    }
  });

export const ingredientIdSchema = z.object({
  id: z.string().uuid(),
});

export const movementIdSchema = z.object({
  id: z.string().uuid(),
});

export const inventoryCategoryIdSchema = z.object({
  id: z.string().uuid(),
});

export const productIdSchema = z.object({
  productId: z.string().uuid(),
});

// ---------------------------------------------------------------------------
// Inventory categories
// ---------------------------------------------------------------------------

export const createInventoryCategorySchema = z
  .object({
    name: nameSchema,
    departmentScope: ingredientScopeSchema,
    description: optionalTextSchema(500),
    sortOrder: z.number().int().min(0).max(100000).optional().default(0),
    isActive: z.boolean().optional().default(true),
  })
  .strict();

export const updateInventoryCategorySchema = z
  .object({
    name: nameSchema.optional(),
    departmentScope: ingredientScopeSchema.optional(),
    description: optionalTextSchema(500),
    sortOrder: z.number().int().min(0).max(100000).optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const inventoryCategoryStatusSchema = z
  .object({
    isActive: z.boolean(),
  })
  .strict();

export const listInventoryCategoriesQuerySchema = z
  .object({
    scope: ingredientScopeSchema.optional(),
    isActive: booleanQuerySchema.optional(),
  })
  .strict();

// ---------------------------------------------------------------------------
// Inventory items (ingredients)
// ---------------------------------------------------------------------------

export const createIngredientSchema = z
  .object({
    name: nameSchema,
    departmentScope: ingredientScopeSchema,
    unitOfMeasure: ingredientUnitSchema,
    lowStockThreshold: quantitySchema.optional().default(0),
    categoryId: z.string().uuid().nullable().optional(),
    isActive: z.boolean().optional().default(true),
  })
  .strict();

export const updateIngredientSchema = z
  .object({
    name: nameSchema.optional(),
    departmentScope: ingredientScopeSchema.optional(),
    unitOfMeasure: ingredientUnitSchema.optional(),
    lowStockThreshold: quantitySchema.optional(),
    categoryId: z.string().uuid().nullable().optional(),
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

export const listIngredientsQuerySchema = z
  .object({
    search: z.string().trim().max(100).optional(),
    scope: ingredientScopeSchema.optional(),
    isActive: booleanQuerySchema.optional(),
    lowStock: booleanQuerySchema.optional(),
    categoryId: z.string().uuid().optional(),
  })
  .strict();

// ---------------------------------------------------------------------------
// Stock receiving (legacy purchase alias + full Phase 10 receipt)
// ---------------------------------------------------------------------------

export const ingredientPurchaseSchema = z
  .object({
    quantity: positiveQuantitySchema,
    reason: reasonSchema.optional(),
    unit: inputUnitSchema.optional(),
    supplierName: optionalTextSchema(150),
    totalCostEtb: moneySchema.optional(),
    receivedAt: z.string().datetime({ offset: true }).optional(),
    deliveryReference: optionalTextSchema(120),
    isPartialDelivery: z.boolean().optional().default(false),
    notes: optionalTextSchema(1000),
    idempotencyKey: idempotencyKeySchema.optional(),
  })
  .strict();

export const recordReceiptSchema = z
  .object({
    quantity: positiveQuantitySchema,
    unit: inputUnitSchema.optional(),
    supplierName: optionalTextSchema(150),
    totalCostEtb: moneySchema.optional(),
    receivedAt: z.string().datetime({ offset: true }).optional(),
    deliveryReference: optionalTextSchema(120),
    isPartialDelivery: z.boolean().optional().default(false),
    notes: optionalTextSchema(1000),
    idempotencyKey: idempotencyKeySchema,
  })
  .strict();

export const listReceiptsQuerySchema = z
  .object({
    ingredientId: z.string().uuid().optional(),
    limit: z.coerce.number().int().min(1).max(200).optional().default(50),
  })
  .strict();

// ---------------------------------------------------------------------------
// Stock adjustments and wastage
// ---------------------------------------------------------------------------

export const ingredientAdjustmentSchema = z
  .object({
    newQuantity: quantitySchema,
    reason: reasonSchema,
    unit: inputUnitSchema.optional(),
    idempotencyKey: idempotencyKeySchema.optional(),
  })
  .strict();

export const productStockAdjustmentSchema = z
  .object({
    newQuantity: quantitySchema,
    reason: reasonSchema,
    unit: inputUnitSchema.optional(),
    idempotencyKey: idempotencyKeySchema.optional(),
  })
  .strict();

export const recordInventoryAdjustmentSchema = z
  .object({
    mode: z.enum(['set', 'delta']),
    movementType: z.enum(['adjustment', 'wastage']),
    quantity: z.number().finite().min(-9_999_999_999.999).max(9_999_999_999.999),
    unit: inputUnitSchema.optional(),
    reason: reasonSchema,
    idempotencyKey: idempotencyKeySchema,
  })
  .strict()
  .superRefine((value, ctx) => {
    if (Math.abs(value.quantity * 1000 - Math.round(value.quantity * 1000)) >= 1e-6) {
      ctx.addIssue({
        code: 'custom',
        path: ['quantity'],
        message: 'Quantity must have at most 3 decimal places.',
      });
    }
    if (value.movementType === 'wastage') {
      if (value.mode !== 'delta') {
        ctx.addIssue({
          code: 'custom',
          path: ['mode'],
          message: 'Wastage must use delta mode.',
        });
      }
      if (value.quantity <= 0) {
        ctx.addIssue({
          code: 'custom',
          path: ['quantity'],
          message: 'Wastage quantity must be greater than zero.',
        });
      }
    } else if (value.mode === 'set' && value.quantity < 0) {
      ctx.addIssue({
        code: 'custom',
        path: ['quantity'],
        message: 'Adjusted quantity cannot be negative.',
      });
    } else if (value.mode === 'delta' && value.quantity === 0) {
      ctx.addIssue({
        code: 'custom',
        path: ['quantity'],
        message: 'Adjustment delta cannot be zero.',
      });
    }
  });

// ---------------------------------------------------------------------------
// Movements, reversal, low stock, valuation
// ---------------------------------------------------------------------------

export const stockMovementsQuerySchema = z
  .object({
    limit: z.coerce.number().int().min(1).max(200).optional().default(50),
  })
  .strict();

export const listAllMovementsQuerySchema = z
  .object({
    itemType: z.enum(['ingredient', 'product']).optional(),
    itemId: z.string().uuid().optional(),
    movementType: movementTypeSchema.optional(),
    limit: z.coerce.number().int().min(1).max(200).optional().default(50),
  })
  .strict();

export const reverseMovementSchema = z
  .object({
    reason: reasonSchema,
    idempotencyKey: idempotencyKeySchema,
  })
  .strict();

export const lowStockQuerySchema = z
  .object({
    status: z.enum(['active', 'resolved']).optional().default('active'),
    itemType: z.enum(['ingredient', 'product']).optional(),
    limit: z.coerce.number().int().min(1).max(200).optional().default(100),
  })
  .strict();

export type CreateInventoryCategoryBody = z.infer<
  typeof createInventoryCategorySchema
>;
export type UpdateInventoryCategoryBody = z.infer<
  typeof updateInventoryCategorySchema
>;
export type InventoryCategoryStatusBody = z.infer<
  typeof inventoryCategoryStatusSchema
>;
export type ListInventoryCategoriesQuery = z.infer<
  typeof listInventoryCategoriesQuerySchema
>;

export type CreateIngredientBody = z.infer<typeof createIngredientSchema>;
export type UpdateIngredientBody = z.infer<typeof updateIngredientSchema>;
export type IngredientStatusBody = z.infer<typeof ingredientStatusSchema>;
export type ListIngredientsQuerySchema = z.infer<
  typeof listIngredientsQuerySchema
>;
export type IngredientPurchaseBody = z.infer<typeof ingredientPurchaseSchema>;
export type RecordReceiptBody = z.infer<typeof recordReceiptSchema>;
export type ListReceiptsQuery = z.infer<typeof listReceiptsQuerySchema>;
export type IngredientAdjustmentBody = z.infer<
  typeof ingredientAdjustmentSchema
>;
export type ProductStockAdjustmentBody = z.infer<
  typeof productStockAdjustmentSchema
>;
export type RecordInventoryAdjustmentBody = z.infer<
  typeof recordInventoryAdjustmentSchema
>;
export type StockMovementsQuery = z.infer<typeof stockMovementsQuerySchema>;
export type ListAllMovementsQuery = z.infer<
  typeof listAllMovementsQuerySchema
>;
export type ReverseMovementBody = z.infer<typeof reverseMovementSchema>;
export type LowStockQuery = z.infer<typeof lowStockQuerySchema>;

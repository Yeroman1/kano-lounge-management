import { z } from 'zod';

const dateQuerySchema = z
  .string()
  .trim()
  .min(1)
  .refine(
    (value) => !Number.isNaN(Date.parse(value)),
    'Use a valid ISO date or timestamp.',
  )
  .transform((value) => new Date(value).toISOString());

export const waiterAccountParamsSchema = z.object({
  waiterId: z.string().uuid(),
});

export const waiterAccountListQuerySchema = z
  .object({
    search: z.string().trim().max(100).optional(),
    includeInactive: z
      .enum(['true', 'false'])
      .optional()
      .default('true')
      .transform((value) => value === 'true'),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(50).optional().default(20),
  })
  .strict();

export const ledgerTransactionsQuerySchema = z
  .object({
    department: z.enum(['bakery', 'drinks']).optional(),
    entryType: z
      .enum([
        'debit_issuance',
        'credit_settlement',
        'adjustment_debit',
        'adjustment_credit',
        'reversal',
      ])
      .optional(),
    from: dateQuerySchema.optional(),
    to: dateQuerySchema.optional(),
    page: z.coerce.number().int().min(1).optional().default(1),
    pageSize: z.coerce.number().int().min(1).max(50).optional().default(20),
  })
  .strict()
  .refine((value) => !value.from || !value.to || value.from <= value.to, {
    message: 'The from date must be before or equal to the to date.',
    path: ['to'],
  });

export type WaiterAccountParams = z.infer<typeof waiterAccountParamsSchema>;
export type WaiterAccountListQuery = z.infer<
  typeof waiterAccountListQuerySchema
>;
export type LedgerTransactionsQuery = z.infer<
  typeof ledgerTransactionsQuerySchema
>;

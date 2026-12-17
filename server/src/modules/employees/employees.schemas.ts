import { z } from 'zod';

export const userRoleSchema = z.enum([
  'admin',
  'baker',
  'bakery_cashier',
  'drinks_cashier',
  'waiter',
]);

const fullNameSchema = z.string().trim().min(1).max(120);

const emailSchema = z
  .string()
  .trim()
  .email()
  .max(254)
  .transform((value) => value.toLowerCase());

const phoneSchema = z.string().trim().min(3).max(30).nullable().optional();

export const updateEmployeeSchema = z
  .object({
    fullName: fullNameSchema.optional(),
    phone: phoneSchema,
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: 'At least one field must be provided.',
  });

export const updateRoleSchema = z
  .object({
    role: userRoleSchema,
  })
  .strict();

export const updateStatusSchema = z
  .object({
    isActive: z.boolean(),
  })
  .strict();

export const employeeIdSchema = z.object({
  id: z.string().uuid(),
});

export type UpdateEmployeeBody = z.infer<typeof updateEmployeeSchema>;
export type UpdateRoleBody = z.infer<typeof updateRoleSchema>;
export type UpdateStatusBody = z.infer<typeof updateStatusSchema>;

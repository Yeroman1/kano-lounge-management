import { AppError } from './appError';

interface SupabaseErrorShape {
  message?: string;
  code?: string;
}

function messageOf(error: SupabaseErrorShape | null): string {
  return (error?.message ?? '').toLowerCase();
}

/**
 * Converts PostgreSQL/Supabase RPC failures into safe application errors.
 * Database functions raise human-readable messages; no internal detail leaks.
 */
export function rpcErrorToAppError(
  error: SupabaseErrorShape | null,
  fallbackCode: string,
  fallbackMessage: string,
): AppError {
  if (!error) {
    return new AppError(500, fallbackCode, fallbackMessage);
  }

  if (error.code === '23505') {
    return new AppError(
      409,
      'DUPLICATE_RECORD',
      'A matching record already exists.',
    );
  }

  if (error.code === '22P02' || error.code === '23502') {
    return new AppError(
      400,
      'VALIDATION_ERROR',
      'One or more values in the request are invalid.',
    );
  }

  if (error.code === '23503') {
    return new AppError(
      409,
      'CONFLICT',
      'The operation conflicts with related records.',
    );
  }

  if (error.code === '23514') {
    return new AppError(
      409,
      'OPERATION_REJECTED',
      'The operation violates a business rule.',
    );
  }

  const message = messageOf(error);

  if (message.includes('not found')) {
    return new AppError(404, 'NOT_FOUND', 'The requested record was not found.');
  }

  if (message.includes('no longer available')) {
    return new AppError(
      409,
      'ORDER_PRODUCT_UNAVAILABLE',
      'One or more selected products are no longer available.',
    );
  }

  if (message.includes('invalid fulfillment status transition')) {
    return new AppError(
      409,
      'FULFILLMENT_STATE_CHANGED',
      'The department fulfillment has already changed. Refresh and try again.',
    );
  }

  if (
    message.includes('can no longer be updated') ||
    message.includes('was cancelled')
  ) {
    return new AppError(
      409,
      'ORDER_STATE_CHANGED',
      'The order can no longer be updated. Refresh and try again.',
    );
  }

  if (message.includes('only open orders can be cancelled')) {
    return new AppError(
      409,
      'ORDER_NOT_CANCELLABLE',
      'Only orders that have not started preparation can be cancelled.',
    );
  }

  if (message.includes('insufficient finished stock')) {
    return new AppError(
      409,
      'INSUFFICIENT_FINISHED_STOCK',
      'There is not enough finished stock on hand to issue these items.',
    );
  }

  if (message.includes('insufficient stock')) {
    return new AppError(
      409,
      'INSUFFICIENT_STOCK',
      'There is not enough stock on hand to complete this operation.',
    );
  }

  if (message.includes('already fully issued')) {
    return new AppError(
      409,
      'FULFILLMENT_ALREADY_ISSUED',
      'This department fulfillment has already been fully issued.',
    );
  }

  if (message.includes('must be ready before issuance')) {
    return new AppError(
      409,
      'FULFILLMENT_NOT_READY',
      'The department fulfillment must be ready before items can be issued.',
    );
  }

  if (
    message.includes('exceeds the requested quantity') ||
    message.includes('exceeds the requested')
  ) {
    return new AppError(
      409,
      'ISSUE_QUANTITY_EXCEEDED',
      'The issued quantity exceeds the requested quantity for one or more items.',
    );
  }

  if (message.includes('does not belong to this department fulfillment')) {
    return new AppError(
      400,
      'INVALID_ISSUE_ITEM',
      'One or more issued items do not belong to this department fulfillment.',
    );
  }

  if (message.includes('must track finished stock')) {
    return new AppError(
      409,
      'FINISHED_STOCK_NOT_TRACKED',
      'This bakery product does not track finished stock and cannot be issued.',
    );
  }

  if (
    message.includes('idempotency key conflict') ||
    message.includes('different receiving operation') ||
    message.includes('different inventory adjustment target') ||
    message.includes('different stock movement reversal')
  ) {
    return new AppError(
      409,
      'IDEMPOTENCY_CONFLICT',
      'This idempotency key was already used for a different inventory operation.',
    );
  }

  if (message.includes('idempotency key')) {
    return new AppError(
      400,
      'VALIDATION_ERROR',
      'A valid idempotency key is required.',
    );
  }

  if (
    message.includes('duplicate order item') ||
    message.includes('valid order item id') ||
    message.includes('quantities must be numeric') ||
    message.includes('quantities must be positive') ||
    message.includes('at least one issued item')
  ) {
    return new AppError(
      400,
      'VALIDATION_ERROR',
      'One or more issuance values in the request are invalid.',
    );
  }

  if (message.includes('only an administrator')) {
    return new AppError(
      403,
      'FORBIDDEN',
      'You do not have permission to perform this action.',
    );
  }

  if (message.includes('only a baker')) {
    return new AppError(
      403,
      'FORBIDDEN',
      'You do not have permission to perform this action.',
    );
  }

  if (message.includes('you can only')) {
    return new AppError(
      403,
      'FORBIDDEN',
      'You do not have permission to perform this action.',
    );
  }

  if (message.includes('incompatible unit conversion')) {
    return new AppError(
      400,
      'INCOMPATIBLE_UNIT_CONVERSION',
      error.message ?? 'The requested unit conversion is invalid.',
    );
  }

  if (message.includes('converted') && message.includes('too small')) {
    return new AppError(
      400,
      'QUANTITY_TOO_SMALL',
      error.message ?? 'The converted quantity is too small.',
    );
  }

  if (
    message.includes('already been reversed') ||
    message.includes('reversal movement cannot be reversed') ||
    message.includes('only manual stock movements')
  ) {
    return new AppError(
      409,
      'MOVEMENT_REVERSAL_REJECTED',
      error.message ?? 'This stock movement cannot be reversed.',
    );
  }

  if (
    message.includes('cannot') ||
    message.includes('must be') ||
    message.includes('required') ||
    message.includes('inactive') ||
    message.includes('limited to') ||
    message.includes('only draft') ||
    message.includes('cannot exceed')
  ) {
    return new AppError(
      409,
      'OPERATION_REJECTED',
      error.message ?? fallbackMessage,
    );
  }

  return new AppError(500, fallbackCode, fallbackMessage);
}

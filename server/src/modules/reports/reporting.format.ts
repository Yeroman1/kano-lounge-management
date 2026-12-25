import { formatAddisDateTime } from './reporting.dates';

export function formatMoney(value: number | string | null | undefined): string {
  const numeric = Number(value ?? 0);
  return (Number.isFinite(numeric) ? numeric : 0).toFixed(2);
}

export function formatEtb(value: number | string | null | undefined): string {
  return `${formatMoney(value)} ETB`;
}

export function formatQuantity(
  value: number | string | null | undefined,
): string {
  const numeric = Number(value ?? 0);
  if (!Number.isFinite(numeric)) {
    return '0';
  }
  return numeric.toFixed(3).replace(/\.?0+$/, '') || '0';
}

export function formatPercent(rate: number | string | null | undefined): string {
  const numeric = Number(rate ?? 0);
  return `${((Number.isFinite(numeric) ? numeric : 0) * 100).toFixed(1)}%`;
}

export function formatYesNo(value: boolean | null | undefined): string {
  return value ? 'Yes' : 'No';
}

export function formatDateTime(value: string | null | undefined): string {
  return value ? formatAddisDateTime(value) : '';
}

export function formatJson(value: Record<string, unknown> | null | undefined): string {
  if (!value || Object.keys(value).length === 0) {
    return '';
  }
  try {
    return JSON.stringify(value);
  } catch {
    return '';
  }
}

export function stockStatusLabel(row: {
  isLowStock: boolean;
  isOutOfStock: boolean;
}): string {
  if (row.isOutOfStock) {
    return 'Out of stock';
  }
  if (row.isLowStock) {
    return 'Low stock';
  }
  return 'In stock';
}

const ENTRY_TYPE_LABELS: Record<string, string> = {
  debit_issuance: 'Issued items (debit)',
  credit_settlement: 'Settlement payment (credit)',
  adjustment_debit: 'Debit adjustment',
  adjustment_credit: 'Credit adjustment',
  reversal: 'Reversal',
};

const MOVEMENT_TYPE_LABELS: Record<string, string> = {
  purchase_in: 'Purchase in',
  production_in: 'Production in',
  ingredient_consume: 'Ingredient consumption',
  sale_issue: 'Sale issue',
  wastage: 'Wastage',
  adjustment: 'Adjustment',
  reversal: 'Reversal',
};

export function entryTypeLabel(value: string): string {
  return ENTRY_TYPE_LABELS[value] ?? value;
}

export function movementTypeLabel(value: string): string {
  return MOVEMENT_TYPE_LABELS[value] ?? value;
}

export function orderStatusLabel(value: string): string {
  const labels: Record<string, string> = {
    open: 'Open',
    in_progress: 'In progress',
    ready: 'Ready',
    collected: 'Collected',
    served: 'Served',
    cancelled: 'Cancelled',
  };
  return labels[value] ?? value;
}

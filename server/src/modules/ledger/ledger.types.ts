import { firstRow, toNumber } from '../inventory/inventory.types';
import { PaginationDto } from '../menu/menu.types';

export type LedgerEntryType =
  | 'debit_issuance'
  | 'credit_settlement'
  | 'adjustment_debit'
  | 'adjustment_credit'
  | 'reversal';

export type LedgerDirection = 'debit' | 'credit';

export type LedgerDepartment = 'bakery' | 'drinks';

export interface LedgerTransactionItemDto {
  productName: string;
  unitOfMeasure: string;
  unitPrice: number;
  quantityIssued: number;
  lineTotal: number;
}

export interface LedgerTransactionDto {
  id: string;
  waiterId: string;
  waiterName: string | null;
  entryType: LedgerEntryType;
  direction: LedgerDirection;
  amount: number;
  currency: 'ETB';
  department: LedgerDepartment | null;
  sourceType: string;
  sourceReference: string;
  orderId: string | null;
  orderNumber: string | null;
  fulfillmentId: string | null;
  issueId: string | null;
  relatedEntryId: string | null;
  description: string;
  recordedById: string;
  recordedByName: string | null;
  createdAt: string;
  items: LedgerTransactionItemDto[];
}

export interface WaiterAccountDto {
  waiterId: string;
  waiterName: string;
  isActive: boolean;
  currency: 'ETB';
  totalDebits: number;
  totalCredits: number;
  outstandingBalance: number;
  bakeryDebits: number;
  bakeryCredits: number;
  bakeryOutstanding: number;
  drinksDebits: number;
  drinksCredits: number;
  drinksOutstanding: number;
  entryCount: number;
  lastEntryAt: string | null;
}

export interface WaiterAccountTotalsDto {
  totalWaiters: number;
  activeWaiters: number;
  totalOutstanding: number;
  totalBakeryOutstanding: number;
  totalDrinksOutstanding: number;
  currency: 'ETB';
}

export interface WaiterAccountDetailDto {
  account: WaiterAccountDto;
  recentTransactions: LedgerTransactionDto[];
}

export interface WaiterAccountPage {
  accounts: WaiterAccountDto[];
  totals: WaiterAccountTotalsDto;
  pagination: PaginationDto;
}

export interface LedgerTransactionPage {
  transactions: LedgerTransactionDto[];
  pagination: PaginationDto;
}

interface LedgerOrderRow {
  order_number: string;
}

interface LedgerUserRow {
  full_name: string;
}

interface LedgerIssueItemRow {
  product_name_snapshot: string;
  unit_of_measure_snapshot: string;
  unit_price_snapshot: number | string;
  quantity_issued: number | string;
  line_total: number | string;
}

interface LedgerIssueRow {
  id: string;
  total_amount: number | string;
  items?: LedgerIssueItemRow[] | null;
}

export interface WaiterAccountRow {
  waiter_id: string;
  waiter_name: string;
  is_active: boolean;
  total_debits_etb: number | string;
  total_credits_etb: number | string;
  outstanding_balance_etb: number | string;
  bakery_debits_etb: number | string;
  bakery_credits_etb: number | string;
  bakery_outstanding_etb: number | string;
  drinks_debits_etb: number | string;
  drinks_credits_etb: number | string;
  drinks_outstanding_etb: number | string;
  entry_count: number | string;
  last_entry_at: string | null;
}

export interface WaiterAccountTotalsRow {
  total_waiters: number | string;
  active_waiters: number | string;
  total_outstanding_etb: number | string;
  total_bakery_outstanding_etb: number | string;
  total_drinks_outstanding_etb: number | string;
}

export interface LedgerTransactionRow {
  id: string;
  waiter_id: string;
  entry_type: LedgerEntryType;
  direction: LedgerDirection;
  amount: number | string;
  currency: 'ETB';
  department: LedgerDepartment | null;
  source_type: string;
  source_reference: string;
  order_id: string | null;
  fulfillment_id: string | null;
  issue_id: string | null;
  related_entry_id: string | null;
  reference_note: string | null;
  recorded_by: string;
  created_at: string;
  order?: LedgerOrderRow | LedgerOrderRow[] | null;
  issue?: LedgerIssueRow | LedgerIssueRow[] | null;
  waiter?: LedgerUserRow | LedgerUserRow[] | null;
  recorded_by_user?: LedgerUserRow | LedgerUserRow[] | null;
}

export const WAITER_ACCOUNT_COLUMNS =
  'waiter_id, waiter_name, is_active, total_debits_etb, total_credits_etb, outstanding_balance_etb, last_entry_at, bakery_debits_etb, bakery_credits_etb, bakery_outstanding_etb, drinks_debits_etb, drinks_credits_etb, drinks_outstanding_etb, entry_count';

export const WAITER_ACCOUNT_TOTALS_COLUMNS =
  'total_waiters, active_waiters, total_outstanding_etb, total_bakery_outstanding_etb, total_drinks_outstanding_etb';

export const LEDGER_TRANSACTION_COLUMNS =
  'id, waiter_id, entry_type, direction, amount, currency, department, source_type, source_reference, order_id, fulfillment_id, issue_id, related_entry_id, reference_note, recorded_by, created_at, order:orders!waiter_ledger_entries_order_id_fkey(order_number), issue:fulfillment_issues!waiter_ledger_entries_issue_id_fkey(id, total_amount, items:fulfillment_issue_items(id, product_name_snapshot, unit_of_measure_snapshot, unit_price_snapshot, quantity_issued, line_total)), waiter:users!waiter_ledger_entries_waiter_id_fkey(full_name), recorded_by_user:users!waiter_ledger_entries_recorded_by_fkey(full_name)';

const SOURCE_TYPE_FALLBACK: Record<LedgerEntryType, string> = {
  debit_issuance: 'fulfillment_issue',
  credit_settlement: 'settlement',
  reversal: 'reversal',
  adjustment_debit: 'adjustment',
  adjustment_credit: 'adjustment',
};

function defaultDescription(row: LedgerTransactionRow): string {
  switch (row.entry_type) {
    case 'debit_issuance':
      return row.department
        ? `Issued ${row.department} items`
        : 'Issued items';
    case 'credit_settlement':
      return 'Settlement payment';
    case 'reversal':
      return 'Reversal of a ledger entry';
    case 'adjustment_debit':
      return 'Debit adjustment';
    case 'adjustment_credit':
      return 'Credit adjustment';
  }
}

export function mapWaiterAccountRow(row: WaiterAccountRow): WaiterAccountDto {
  return {
    waiterId: row.waiter_id,
    waiterName: row.waiter_name,
    isActive: row.is_active,
    currency: 'ETB',
    totalDebits: toNumber(row.total_debits_etb),
    totalCredits: toNumber(row.total_credits_etb),
    outstandingBalance: toNumber(row.outstanding_balance_etb),
    bakeryDebits: toNumber(row.bakery_debits_etb),
    bakeryCredits: toNumber(row.bakery_credits_etb),
    bakeryOutstanding: toNumber(row.bakery_outstanding_etb),
    drinksDebits: toNumber(row.drinks_debits_etb),
    drinksCredits: toNumber(row.drinks_credits_etb),
    drinksOutstanding: toNumber(row.drinks_outstanding_etb),
    entryCount: toNumber(row.entry_count),
    lastEntryAt: row.last_entry_at,
  };
}

export function mapWaiterAccountTotalsRow(
  row: WaiterAccountTotalsRow,
): WaiterAccountTotalsDto {
  return {
    totalWaiters: toNumber(row.total_waiters),
    activeWaiters: toNumber(row.active_waiters),
    totalOutstanding: toNumber(row.total_outstanding_etb),
    totalBakeryOutstanding: toNumber(row.total_bakery_outstanding_etb),
    totalDrinksOutstanding: toNumber(row.total_drinks_outstanding_etb),
    currency: 'ETB',
  };
}

export function mapLedgerTransactionRow(
  row: LedgerTransactionRow,
): LedgerTransactionDto {
  const order = firstRow(row.order);
  const issue = firstRow(row.issue);
  const waiter = firstRow(row.waiter);
  const recordedBy = firstRow(row.recorded_by_user);

  const items = (issue?.items ?? [])
    .map((item) => ({
      productName: item.product_name_snapshot,
      unitOfMeasure: item.unit_of_measure_snapshot,
      unitPrice: toNumber(item.unit_price_snapshot),
      quantityIssued: toNumber(item.quantity_issued),
      lineTotal: toNumber(item.line_total),
    }))
    .sort((a, b) => a.productName.localeCompare(b.productName));

  return {
    id: row.id,
    waiterId: row.waiter_id,
    waiterName: waiter?.full_name ?? null,
    entryType: row.entry_type,
    direction: row.direction,
    amount: toNumber(row.amount),
    currency: row.currency,
    department: row.department,
    sourceType: row.source_type || SOURCE_TYPE_FALLBACK[row.entry_type],
    sourceReference:
      row.source_reference ||
      row.issue_id ||
      row.order_id ||
      row.related_entry_id ||
      row.id,
    orderId: row.order_id,
    orderNumber: order?.order_number ?? null,
    fulfillmentId: row.fulfillment_id,
    issueId: row.issue_id,
    relatedEntryId: row.related_entry_id,
    description:
      row.reference_note?.trim() || defaultDescription(row),
    recordedById: row.recorded_by,
    recordedByName: recordedBy?.full_name ?? null,
    createdAt: row.created_at,
    items,
  };
}

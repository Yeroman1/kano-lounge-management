import { SupabaseClient } from '@supabase/supabase-js';

import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { AuthContext } from '../auth/auth.service';
import { escapeLikePattern } from '../menu/menu.visibility';
import { PaginationDto } from '../menu/menu.types';
import {
  LedgerTransactionsQuery,
  WaiterAccountListQuery,
} from './ledger.schemas';
import {
  LEDGER_TRANSACTION_COLUMNS,
  LedgerTransactionDto,
  LedgerTransactionPage,
  LedgerTransactionRow,
  mapLedgerTransactionRow,
  mapWaiterAccountRow,
  mapWaiterAccountTotalsRow,
  WAITER_ACCOUNT_COLUMNS,
  WAITER_ACCOUNT_TOTALS_COLUMNS,
  WaiterAccountDetailDto,
  WaiterAccountDto,
  WaiterAccountPage,
  WaiterAccountRow,
  WaiterAccountTotalsRow,
} from './ledger.types';

const RECENT_TRANSACTION_LIMIT = 5;

function pagination(
  page: number,
  pageSize: number,
  total: number,
): PaginationDto {
  return {
    page,
    pageSize,
    total,
    totalPages: total === 0 ? 0 : Math.ceil(total / pageSize),
  };
}

export interface LedgerService {
  getMyAccount(actor: AuthContext): Promise<WaiterAccountDetailDto>;
  getMyTransactions(
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage>;
  listAccounts(
    actor: AuthContext,
    query: WaiterAccountListQuery,
  ): Promise<WaiterAccountPage>;
  getAccount(
    waiterId: string,
    actor: AuthContext,
  ): Promise<WaiterAccountDetailDto>;
  listTransactionsForWaiter(
    waiterId: string,
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage>;
}

function assertWaiter(actor: AuthContext): void {
  if (actor.role !== 'waiter') {
    throw new AppError(
      403,
      'FORBIDDEN',
      'Only waiters can access their own account.',
    );
  }
}

function assertAdmin(actor: AuthContext): void {
  if (actor.role !== 'admin') {
    throw new AppError(
      403,
      'FORBIDDEN',
      'Only administrators can access all waiter accounts.',
    );
  }
}

export class SupabaseLedgerService implements LedgerService {
  constructor(
    private readonly getClient: () => SupabaseClient = getSupabaseAdminClient,
  ) {}

  async getMyAccount(actor: AuthContext): Promise<WaiterAccountDetailDto> {
    assertWaiter(actor);
    return this.loadAccountDetail(actor.userId);
  }

  async getMyTransactions(
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage> {
    assertWaiter(actor);
    return this.loadTransactions(actor.userId, query);
  }

  async listAccounts(
    actor: AuthContext,
    query: WaiterAccountListQuery,
  ): Promise<WaiterAccountPage> {
    assertAdmin(actor);

    const client = this.getClient();
    const from = (query.page - 1) * query.pageSize;
    const to = from + query.pageSize - 1;

    let request = client
      .from('waiter_account_balances')
      .select(WAITER_ACCOUNT_COLUMNS, { count: 'exact' });

    if (query.search && query.search.length > 0) {
      const search = escapeLikePattern(query.search);
      request = request.ilike('waiter_name', `%${search}%`);
    }

    if (!query.includeInactive) {
      request = request.eq('is_active', true);
    }

    const [accountsResult, totalsResult] = await Promise.all([
      request
        .order('waiter_name', { ascending: true })
        .range(from, to),
      client
        .from('waiter_account_totals')
        .select(WAITER_ACCOUNT_TOTALS_COLUMNS)
        .single(),
    ]);

    if (accountsResult.error || totalsResult.error) {
      throw new AppError(
        500,
        'WAITER_ACCOUNTS_FAILED',
        'Unable to load waiter accounts.',
      );
    }

    const total = accountsResult.count ?? 0;

    return {
      accounts: ((accountsResult.data ?? []) as WaiterAccountRow[]).map(
        mapWaiterAccountRow,
      ),
      totals: mapWaiterAccountTotalsRow(
        totalsResult.data as WaiterAccountTotalsRow,
      ),
      pagination: pagination(query.page, query.pageSize, total),
    };
  }

  async getAccount(
    waiterId: string,
    actor: AuthContext,
  ): Promise<WaiterAccountDetailDto> {
    assertAdmin(actor);
    return this.loadAccountDetail(waiterId);
  }

  async listTransactionsForWaiter(
    waiterId: string,
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage> {
    assertAdmin(actor);
    return this.loadTransactions(waiterId, query);
  }

  private async loadAccountDetail(
    waiterId: string,
  ): Promise<WaiterAccountDetailDto> {
    const client = this.getClient();
    const { data, error } = await client
      .from('waiter_account_balances')
      .select(WAITER_ACCOUNT_COLUMNS)
      .eq('waiter_id', waiterId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'WAITER_ACCOUNT_FAILED',
        'Unable to load the waiter account.',
      );
    }

    if (!data) {
      throw new AppError(
        404,
        'WAITER_ACCOUNT_NOT_FOUND',
        'Waiter account not found.',
      );
    }

    const recentTransactions = await this.loadRecentTransactions(
      waiterId,
      RECENT_TRANSACTION_LIMIT,
    );

    return {
      account: mapWaiterAccountRow(data as WaiterAccountRow),
      recentTransactions,
    };
  }

  private async loadRecentTransactions(
    waiterId: string,
    limit: number,
  ): Promise<LedgerTransactionDto[]> {
    const client = this.getClient();
    const { data, error } = await client
      .from('waiter_ledger_entries')
      .select(LEDGER_TRANSACTION_COLUMNS)
      .eq('waiter_id', waiterId)
      .order('created_at', { ascending: false })
      .limit(limit);

    if (error) {
      throw new AppError(
        500,
        'LEDGER_TRANSACTIONS_FAILED',
        'Unable to load ledger transactions.',
      );
    }

    return ((data ?? []) as LedgerTransactionRow[]).map(
      mapLedgerTransactionRow,
    );
  }

  private async loadTransactions(
    waiterId: string,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage> {
    const client = this.getClient();
    const from = (query.page - 1) * query.pageSize;
    const to = from + query.pageSize - 1;

    let request = client
      .from('waiter_ledger_entries')
      .select(LEDGER_TRANSACTION_COLUMNS, { count: 'exact' })
      .eq('waiter_id', waiterId);

    if (query.department) {
      request = request.eq('department', query.department);
    }

    if (query.entryType) {
      request = request.eq('entry_type', query.entryType);
    }

    if (query.from) {
      request = request.gte('created_at', query.from);
    }

    if (query.to) {
      request = request.lte('created_at', query.to);
    }

    const { data, error, count } = await request
      .order('created_at', { ascending: false })
      .range(from, to);

    if (error) {
      throw new AppError(
        500,
        'LEDGER_TRANSACTIONS_FAILED',
        'Unable to load ledger transactions.',
      );
    }

    const total = count ?? 0;

    return {
      transactions: ((data ?? []) as LedgerTransactionRow[]).map(
        mapLedgerTransactionRow,
      ),
      pagination: pagination(query.page, query.pageSize, total),
    };
  }
}

export const ledgerService = new SupabaseLedgerService();

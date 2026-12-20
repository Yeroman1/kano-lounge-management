import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';

import { errorHandler } from '../src/middleware/errorHandler';
import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import {
  LedgerTransactionsQuery,
  WaiterAccountListQuery,
} from '../src/modules/ledger/ledger.schemas';
import { LedgerService } from '../src/modules/ledger/ledger.service';
import { createLedgerRouter } from '../src/modules/ledger/ledger.routes';
import {
  LedgerTransactionDto,
  LedgerTransactionPage,
  WaiterAccountDetailDto,
  WaiterAccountDto,
  WaiterAccountPage,
} from '../src/modules/ledger/ledger.types';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const OTHER_WAITER_ID = '88888888-8888-4888-8888-888888888888';

const ACCOUNT: WaiterAccountDto = {
  waiterId: ACTOR_ID,
  waiterName: 'Demo Waiter One',
  isActive: true,
  currency: 'ETB',
  totalDebits: 120,
  totalCredits: 20,
  outstandingBalance: 100,
  bakeryDebits: 70,
  bakeryCredits: 10,
  bakeryOutstanding: 60,
  drinksDebits: 50,
  drinksCredits: 10,
  drinksOutstanding: 40,
  entryCount: 3,
  lastEntryAt: '2026-12-16T10:00:00.000Z',
};

const TRANSACTION: LedgerTransactionDto = {
  id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  waiterId: ACTOR_ID,
  waiterName: 'Demo Waiter One',
  entryType: 'debit_issuance',
  direction: 'debit',
  amount: 35,
  currency: 'ETB',
  department: 'bakery',
  sourceType: 'fulfillment_issue',
  sourceReference: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  orderId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  orderNumber: 'ORD-000123',
  fulfillmentId: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  issueId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  relatedEntryId: null,
  description: 'Issued bakery items for ORD-000123',
  recordedById: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  recordedByName: 'Demo Bakery Cashier',
  createdAt: '2026-12-16T10:00:00.000Z',
  items: [
    {
      productName: 'Fresh Bread',
      unitOfMeasure: 'unit',
      unitPrice: 35,
      quantityIssued: 1,
      lineTotal: 35,
    },
  ],
};

function page<T>(
  items: T[],
  pageNumber = 1,
  pageSize = 20,
): { items: T[]; pagination: { page: number; pageSize: number; total: number; totalPages: number } } {
  return {
    items,
    pagination: {
      page: pageNumber,
      pageSize,
      total: items.length,
      totalPages: items.length === 0 ? 0 : 1,
    },
  };
}

class FakeLedgerService implements LedgerService {
  lastMyAccountActor: AuthContext | null = null;
  lastMyTransactionsQuery: LedgerTransactionsQuery | null = null;
  lastListQuery: WaiterAccountListQuery | null = null;
  lastAccountId: string | null = null;
  lastAccountActor: AuthContext | null = null;
  lastAdminTransactionsId: string | null = null;
  lastAdminTransactionsQuery: LedgerTransactionsQuery | null = null;

  async getMyAccount(actor: AuthContext): Promise<WaiterAccountDetailDto> {
    this.lastMyAccountActor = actor;
    return { account: ACCOUNT, recentTransactions: [TRANSACTION] };
  }

  async getMyTransactions(
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage> {
    this.lastMyAccountActor = actor;
    this.lastMyTransactionsQuery = query;
    return {
      transactions: [TRANSACTION],
      pagination: page([TRANSACTION], query.page, query.pageSize).pagination,
    };
  }

  async listAccounts(
    actor: AuthContext,
    query: WaiterAccountListQuery,
  ): Promise<WaiterAccountPage> {
    this.lastAccountActor = actor;
    this.lastListQuery = query;
    return {
      accounts: [ACCOUNT],
      totals: {
        totalWaiters: 1,
        activeWaiters: 1,
        totalOutstanding: 100,
        totalBakeryOutstanding: 60,
        totalDrinksOutstanding: 40,
        currency: 'ETB',
      },
      pagination: page([ACCOUNT], query.page, query.pageSize).pagination,
    };
  }

  async getAccount(
    waiterId: string,
    actor: AuthContext,
  ): Promise<WaiterAccountDetailDto> {
    this.lastAccountId = waiterId;
    this.lastAccountActor = actor;
    return { account: { ...ACCOUNT, waiterId }, recentTransactions: [TRANSACTION] };
  }

  async listTransactionsForWaiter(
    waiterId: string,
    actor: AuthContext,
    query: LedgerTransactionsQuery,
  ): Promise<LedgerTransactionPage> {
    this.lastAdminTransactionsId = waiterId;
    this.lastAccountActor = actor;
    this.lastAdminTransactionsQuery = query;
    return {
      transactions: [TRANSACTION],
      pagination: page([TRANSACTION], query.page, query.pageSize).pagination,
    };
  }
}

function fakeAuth(role: UserRole, userId = ACTOR_ID): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: userId, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(
  service: FakeLedgerService,
  auth: RequestHandler = fakeAuth('waiter'),
): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/waiter-accounts', createLedgerRouter(service, auth));
  app.use(errorHandler);
  return app;
}

test('waiter can read their own account and filtered history', async () => {
  const service = new FakeLedgerService();

  await withServer(buildApp(service, fakeAuth('waiter')), async (baseUrl) => {
    const account = await fetch(`${baseUrl}/api/v1/waiter-accounts/me`);
    assert.equal(account.status, 200);
    assert.equal(service.lastMyAccountActor?.userId, ACTOR_ID);

    const history = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/me/transactions?department=bakery&entryType=debit_issuance&from=2026-12-01&page=2&pageSize=5`,
    );
    assert.equal(history.status, 200);
    assert.equal(service.lastMyTransactionsQuery?.department, 'bakery');
    assert.equal(service.lastMyTransactionsQuery?.entryType, 'debit_issuance');
    assert.equal(service.lastMyTransactionsQuery?.page, 2);
    assert.equal(service.lastMyTransactionsQuery?.pageSize, 5);
  });
});

test('waiter cannot access administrator account endpoints', async () => {
  const service = new FakeLedgerService();

  await withServer(buildApp(service, fakeAuth('waiter')), async (baseUrl) => {
    const list = await fetch(`${baseUrl}/api/v1/waiter-accounts`);
    assert.equal(list.status, 403);

    const detail = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${OTHER_WAITER_ID}`,
    );
    assert.equal(detail.status, 403);

    const history = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${OTHER_WAITER_ID}/transactions`,
    );
    assert.equal(history.status, 403);
  });
});

test('admin can list, search, and inspect waiter accounts', async () => {
  const service = new FakeLedgerService();

  await withServer(buildApp(service, fakeAuth('admin')), async (baseUrl) => {
    const list = await fetch(
      `${baseUrl}/api/v1/waiter-accounts?search=Demo&includeInactive=false&page=1&pageSize=10`,
    );
    assert.equal(list.status, 200);
    assert.equal(service.lastListQuery?.search, 'Demo');
    assert.equal(service.lastListQuery?.includeInactive, false);
    assert.equal(service.lastListQuery?.pageSize, 10);

    const detail = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${ACTOR_ID}`,
    );
    assert.equal(detail.status, 200);
    assert.equal(service.lastAccountId, ACTOR_ID);

    const history = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${ACTOR_ID}/transactions?entryType=reversal`,
    );
    assert.equal(history.status, 200);
    assert.equal(service.lastAdminTransactionsId, ACTOR_ID);
    assert.equal(service.lastAdminTransactionsQuery?.entryType, 'reversal');
  });
});

test('admin cannot use waiter self-service endpoints', async () => {
  const service = new FakeLedgerService();

  await withServer(buildApp(service, fakeAuth('admin')), async (baseUrl) => {
    const account = await fetch(`${baseUrl}/api/v1/waiter-accounts/me`);
    assert.equal(account.status, 403);

    const history = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/me/transactions`,
    );
    assert.equal(history.status, 403);
  });
});

test('cashier and baker roles cannot access waiter accounts', async () => {
  for (const role of [
    'bakery_cashier',
    'drinks_cashier',
    'baker',
  ] as UserRole[]) {
    const service = new FakeLedgerService();
    await withServer(buildApp(service, fakeAuth(role)), async (baseUrl) => {
      const response = await fetch(
        `${baseUrl}/api/v1/waiter-accounts/me`,
      );
      assert.equal(response.status, 403);
    });
  }
});

test('unauthenticated requests are rejected', async () => {
  const service = new FakeLedgerService();
  const app = buildApp(service, (_req, _res, next) => next());

  await withServer(app, async (baseUrl) => {
    const response = await fetch(`${baseUrl}/api/v1/waiter-accounts/me`);
    assert.equal(response.status, 401);
  });
});

test('invalid account ids and query parameters return 400', async () => {
  const service = new FakeLedgerService();

  await withServer(buildApp(service, fakeAuth('admin')), async (baseUrl) => {
    const badId = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/not-a-uuid`,
    );
    assert.equal(badId.status, 400);

    const badPage = await fetch(
      `${baseUrl}/api/v1/waiter-accounts?page=0`,
    );
    assert.equal(badPage.status, 400);

    const badType = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${ACTOR_ID}/transactions?entryType=payment`,
    );
    assert.equal(badType.status, 400);

    const badDate = await fetch(
      `${baseUrl}/api/v1/waiter-accounts/${ACTOR_ID}/transactions?from=not-a-date`,
    );
    assert.equal(badDate.status, 400);
  });
});

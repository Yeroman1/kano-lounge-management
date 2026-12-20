import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/features/ledger/domain/ledger_models.dart';

void main() {
  test('parses a waiter account detail response', () {
    final detail = WaiterAccountDetail.fromJson({
      'account': {
        'waiterId': 'waiter-1',
        'waiterName': 'Amina Yusuf',
        'isActive': true,
        'currency': 'ETB',
        'totalDebits': '185.50',
        'totalCredits': 65,
        'outstandingBalance': '120.50',
        'bakeryDebits': 120,
        'bakeryCredits': 20,
        'bakeryOutstanding': 100,
        'drinksDebits': 65.5,
        'drinksCredits': 45,
        'drinksOutstanding': 20.5,
        'entryCount': 3,
        'lastEntryAt': '2026-12-13T10:15:00.000Z',
      },
      'recentTransactions': [
        {
          'id': 'entry-1',
          'waiterId': 'waiter-1',
          'waiterName': 'Amina Yusuf',
          'entryType': 'debit_issuance',
          'direction': 'debit',
          'amount': 120.5,
          'currency': 'ETB',
          'department': 'bakery',
          'sourceType': 'fulfillment_issue',
          'sourceReference': 'issue-1',
          'orderId': 'order-1',
          'orderNumber': 'ORD-0001',
          'fulfillmentId': 'fulfillment-1',
          'issueId': 'issue-1',
          'relatedEntryId': null,
          'description': 'Issued bakery items',
          'recordedById': 'cashier-1',
          'recordedByName': 'Bakery Cashier',
          'createdAt': '2026-12-13T10:15:00.000Z',
          'items': [
            {
              'productName': 'Fresh Bread',
              'unitOfMeasure': 'unit',
              'unitPrice': 60.25,
              'quantityIssued': 2,
              'lineTotal': 120.5,
            },
          ],
        },
      ],
    });

    expect(detail.account.waiterName, 'Amina Yusuf');
    expect(detail.account.outstandingLabel, 'ETB 120.50');
    expect(detail.account.bakeryOutstandingLabel, 'ETB 100.00');
    expect(detail.account.drinksOutstandingLabel, 'ETB 20.50');
    expect(detail.account.entryCount, 3);
    expect(detail.recentTransactions, hasLength(1));

    final transaction = detail.recentTransactions.single;
    expect(transaction.entryType, LedgerEntryType.debitIssuance);
    expect(transaction.direction, LedgerDirection.debit);
    expect(transaction.department, LedgerDepartment.bakery);
    expect(transaction.isDebit, isTrue);
    expect(transaction.signedAmountLabel, '+ETB 120.50');
    expect(transaction.itemsSummary, '2 unit Fresh Bread');
  });

  test('parses a paginated ledger response and transaction types', () {
    final page = LedgerTransactionPage.fromJson({
      'transactions': [
        {
          'id': 'entry-2',
          'waiterId': 'waiter-1',
          'entryType': 'credit_settlement',
          'direction': 'credit',
          'amount': 25,
          'currency': 'ETB',
          'department': null,
          'sourceType': 'settlement',
          'sourceReference': 'settlement-1',
          'description': 'Settlement payment',
          'recordedById': 'admin-1',
          'createdAt': '2026-12-13T11:00:00.000Z',
          'items': [],
        },
      ],
      'pagination': {'page': 2, 'pageSize': 20, 'total': 21, 'totalPages': 2},
    });

    expect(page.page, 2);
    expect(page.total, 21);
    expect(
      page.transactions.single.entryType,
      LedgerEntryType.creditSettlement,
    );
    expect(page.transactions.single.direction, LedgerDirection.credit);
    expect(page.transactions.single.department, isNull);
    expect(page.transactions.single.signedAmountLabel, '-ETB 25.00');
    expect(page.transactions.single.itemsSummary, isEmpty);
  });

  test('query parameters and equality support provider families', () {
    final from = DateTime.utc(2026, 12, 1);
    final to = DateTime.utc(2026, 12, 13, 23, 59, 59);
    final query = LedgerTransactionsQuery(
      department: LedgerDepartment.drinks,
      entryType: LedgerEntryType.debitIssuance,
      from: from,
      to: to,
      page: 2,
    );
    final copy = LedgerTransactionsQuery(
      department: LedgerDepartment.drinks,
      entryType: LedgerEntryType.debitIssuance,
      from: from,
      to: to,
      page: 2,
    );

    expect(query, copy);
    expect(query.hashCode, copy.hashCode);
    expect(query.toQueryParameters(), {
      'department': 'drinks',
      'entryType': 'debit_issuance',
      'from': from.toIso8601String(),
      'to': to.toIso8601String(),
      'page': '2',
      'pageSize': '20',
    });

    const accountQuery = WaiterAccountListQuery(
      search: 'Amina',
      includeInactive: false,
      page: 3,
    );
    expect(
      accountQuery,
      const WaiterAccountListQuery(
        search: 'Amina',
        includeInactive: false,
        page: 3,
      ),
    );
    expect(accountQuery.toQueryParameters(), {
      'search': 'Amina',
      'includeInactive': 'false',
      'page': '3',
      'pageSize': '20',
    });
  });

  test('account with no entries uses a friendly empty last activity label', () {
    final account = WaiterAccount.fromJson({
      'waiterId': 'waiter-2',
      'waiterName': 'Bereket Tesfaye',
      'isActive': false,
      'outstandingBalance': 0,
      'entryCount': 0,
      'lastEntryAt': null,
    });

    expect(account.hasOutstanding, isFalse);
    expect(account.lastEntryLabel, 'No transactions yet');
    expect(account.outstandingLabel, 'ETB 0.00');
  });
}

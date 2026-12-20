import 'dart:math';

import 'package:kano_lounge_client/features/ledger/domain/ledger_models.dart';
import 'package:kano_lounge_client/features/ledger/domain/ledger_repository.dart';

WaiterAccount testWaiterAccount({
  String waiterId = 'waiter-1',
  String waiterName = 'Amina Yusuf',
  bool isActive = true,
  double totalDebits = 185.5,
  double totalCredits = 65,
  double outstandingBalance = 120.5,
  double bakeryDebits = 120,
  double bakeryCredits = 20,
  double bakeryOutstanding = 100,
  double drinksDebits = 65.5,
  double drinksCredits = 45,
  double drinksOutstanding = 20.5,
  int entryCount = 3,
  DateTime? lastEntryAt,
}) {
  return WaiterAccount(
    waiterId: waiterId,
    waiterName: waiterName,
    isActive: isActive,
    currency: 'ETB',
    totalDebits: totalDebits,
    totalCredits: totalCredits,
    outstandingBalance: outstandingBalance,
    bakeryDebits: bakeryDebits,
    bakeryCredits: bakeryCredits,
    bakeryOutstanding: bakeryOutstanding,
    drinksDebits: drinksDebits,
    drinksCredits: drinksCredits,
    drinksOutstanding: drinksOutstanding,
    entryCount: entryCount,
    lastEntryAt: lastEntryAt ?? DateTime.utc(2026, 12, 13, 10, 15),
  );
}

LedgerTransaction testLedgerTransaction({
  String id = 'entry-1',
  String waiterId = 'waiter-1',
  String waiterName = 'Amina Yusuf',
  LedgerEntryType entryType = LedgerEntryType.debitIssuance,
  LedgerDirection direction = LedgerDirection.debit,
  double amount = 120.5,
  LedgerDepartment? department = LedgerDepartment.bakery,
  String sourceType = 'fulfillment_issue',
  String sourceReference = 'issue-1',
  String? orderId = 'order-1',
  String? orderNumber = 'ORD-0001',
  String? fulfillmentId = 'fulfillment-1',
  String? issueId = 'issue-1',
  String? relatedEntryId,
  String description = 'Issued bakery items',
  String recordedById = 'cashier-1',
  String recordedByName = 'Bakery Cashier',
  DateTime? createdAt,
  List<LedgerTransactionItem>? items,
}) {
  return LedgerTransaction(
    id: id,
    waiterId: waiterId,
    waiterName: waiterName,
    entryType: entryType,
    direction: direction,
    amount: amount,
    currency: 'ETB',
    department: department,
    sourceType: sourceType,
    sourceReference: sourceReference,
    orderId: orderId,
    orderNumber: orderNumber,
    fulfillmentId: fulfillmentId,
    issueId: issueId,
    relatedEntryId: relatedEntryId,
    description: description,
    recordedById: recordedById,
    recordedByName: recordedByName,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 13, 10, 15),
    items:
        items ??
        const [
          LedgerTransactionItem(
            productName: 'Fresh Bread',
            unitOfMeasure: 'unit',
            unitPrice: 60.25,
            quantityIssued: 2,
            lineTotal: 120.5,
          ),
        ],
  );
}

WaiterAccountDetail testWaiterAccountDetail({
  WaiterAccount? account,
  List<LedgerTransaction>? recentTransactions,
}) {
  return WaiterAccountDetail(
    account: account ?? testWaiterAccount(),
    recentTransactions: recentTransactions ?? [testLedgerTransaction()],
  );
}

WaiterAccountTotals totalsFor(List<WaiterAccount> accounts) {
  double sum(double Function(WaiterAccount account) value) {
    return accounts.fold(0, (total, account) => total + value(account));
  }

  return WaiterAccountTotals(
    totalWaiters: accounts.length,
    activeWaiters: accounts.where((account) => account.isActive).length,
    totalOutstanding: sum((account) => account.outstandingBalance),
    totalBakeryOutstanding: sum((account) => account.bakeryOutstanding),
    totalDrinksOutstanding: sum((account) => account.drinksOutstanding),
    currency: 'ETB',
  );
}

WaiterAccountPage testWaiterAccountPage({
  List<WaiterAccount>? accounts,
  int page = 1,
  int pageSize = 20,
}) {
  final values = accounts ?? [testWaiterAccount()];
  return WaiterAccountPage(
    accounts: values,
    totals: totalsFor(values),
    page: page,
    pageSize: pageSize,
    total: values.length,
    totalPages: values.isEmpty ? 0 : (values.length / pageSize).ceil(),
  );
}

LedgerTransactionPage testLedgerTransactionPage({
  List<LedgerTransaction>? transactions,
  int page = 1,
  int pageSize = 20,
}) {
  final values = transactions ?? [testLedgerTransaction()];
  return LedgerTransactionPage(
    transactions: values,
    page: page,
    pageSize: pageSize,
    total: values.length,
    totalPages: values.isEmpty ? 0 : (values.length / pageSize).ceil(),
  );
}

class FakeLedgerRepository implements LedgerRepository {
  FakeLedgerRepository({
    WaiterAccountDetail? myAccount,
    List<LedgerTransaction>? myTransactions,
    List<WaiterAccount>? accounts,
    Map<String, WaiterAccountDetail>? accountDetails,
    Map<String, List<LedgerTransaction>>? transactionsByWaiter,
  }) : myAccount = myAccount ?? testWaiterAccountDetail(),
       myTransactions = myTransactions ?? [testLedgerTransaction()],
       accounts = accounts ?? [testWaiterAccount()],
       accountDetails = accountDetails ?? {},
       transactionsByWaiter = transactionsByWaiter ?? {};

  final WaiterAccountDetail myAccount;
  final List<LedgerTransaction> myTransactions;
  final List<WaiterAccount> accounts;
  final Map<String, WaiterAccountDetail> accountDetails;
  final Map<String, List<LedgerTransaction>> transactionsByWaiter;

  LedgerTransactionsQuery? lastMyTransactionsQuery;
  WaiterAccountListQuery? lastAccountsQuery;
  LedgerTransactionsQuery? lastWaiterTransactionsQuery;
  String? lastWaiterTransactionsId;
  int myTransactionsCallCount = 0;
  int accountsCallCount = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<WaiterAccountDetail> getMyAccount() async => myAccount;

  @override
  Future<LedgerTransactionPage> getMyTransactions(
    LedgerTransactionsQuery query,
  ) async {
    myTransactionsCallCount += 1;
    lastMyTransactionsQuery = query;
    return _transactionPage(
      _filterTransactions(myTransactions, query),
      query.page,
      query.pageSize,
    );
  }

  @override
  Future<WaiterAccountPage> listAccounts(WaiterAccountListQuery query) async {
    accountsCallCount += 1;
    lastAccountsQuery = query;
    final search = query.search?.trim().toLowerCase();
    final filtered = accounts
        .where((account) {
          if (!query.includeInactive && !account.isActive) {
            return false;
          }
          if (search == null || search.isEmpty) {
            return true;
          }
          return account.waiterName.toLowerCase().contains(search) ||
              account.waiterId.toLowerCase().contains(search);
        })
        .toList(growable: false);
    final start = (query.page - 1) * query.pageSize;
    final end = min(start + query.pageSize, filtered.length);
    final pageAccounts = start >= filtered.length
        ? const <WaiterAccount>[]
        : filtered.sublist(start, end);

    return WaiterAccountPage(
      accounts: pageAccounts,
      totals: totalsFor(accounts),
      page: query.page,
      pageSize: query.pageSize,
      total: filtered.length,
      totalPages: filtered.isEmpty
          ? 0
          : (filtered.length / query.pageSize).ceil(),
    );
  }

  @override
  Future<WaiterAccountDetail> getAccount(String waiterId) async {
    final existing = accountDetails[waiterId];
    if (existing != null) {
      return existing;
    }
    final account = accounts.firstWhere(
      (value) => value.waiterId == waiterId,
      orElse: () => testWaiterAccount(waiterId: waiterId),
    );
    final transactions = transactionsByWaiter[waiterId] ?? const [];
    return WaiterAccountDetail(
      account: account,
      recentTransactions: transactions.take(5).toList(growable: false),
    );
  }

  @override
  Future<LedgerTransactionPage> listTransactionsForWaiter(
    String waiterId,
    LedgerTransactionsQuery query,
  ) async {
    lastWaiterTransactionsId = waiterId;
    lastWaiterTransactionsQuery = query;
    final transactions = transactionsByWaiter[waiterId] ?? myTransactions;
    return _transactionPage(
      _filterTransactions(
        transactions.where((entry) => entry.waiterId == waiterId),
        query,
      ),
      query.page,
      query.pageSize,
    );
  }

  List<LedgerTransaction> _filterTransactions(
    Iterable<LedgerTransaction> transactions,
    LedgerTransactionsQuery query,
  ) {
    return transactions
        .where((transaction) {
          if (query.department != null &&
              transaction.department != query.department) {
            return false;
          }
          if (query.entryType != null &&
              transaction.entryType != query.entryType) {
            return false;
          }
          final createdAt = transaction.createdAt;
          if (query.from != null &&
              createdAt != null &&
              createdAt.isBefore(query.from!)) {
            return false;
          }
          if (query.to != null &&
              createdAt != null &&
              createdAt.isAfter(query.to!)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  LedgerTransactionPage _transactionPage(
    List<LedgerTransaction> transactions,
    int page,
    int pageSize,
  ) {
    final start = (page - 1) * pageSize;
    final end = min(start + pageSize, transactions.length);
    final pageTransactions = start >= transactions.length
        ? const <LedgerTransaction>[]
        : transactions.sublist(start, end);
    return LedgerTransactionPage(
      transactions: pageTransactions,
      page: page,
      pageSize: pageSize,
      total: transactions.length,
      totalPages: transactions.isEmpty
          ? 0
          : (transactions.length / pageSize).ceil(),
    );
  }
}

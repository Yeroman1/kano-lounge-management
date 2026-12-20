enum LedgerEntryType {
  debitIssuance('debit_issuance', 'Issuance'),
  creditSettlement('credit_settlement', 'Settlement'),
  adjustmentDebit('adjustment_debit', 'Debit adjustment'),
  adjustmentCredit('adjustment_credit', 'Credit adjustment'),
  reversal('reversal', 'Reversal');

  const LedgerEntryType(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static LedgerEntryType fromWire(Object? value) {
    for (final type in LedgerEntryType.values) {
      if (type.wireValue == value) {
        return type;
      }
    }
    return LedgerEntryType.debitIssuance;
  }
}

enum LedgerDirection {
  debit('debit', 'Debit'),
  credit('credit', 'Credit');

  const LedgerDirection(this.wireValue, this.label);

  final String wireValue;
  final String label;

  bool get isDebit => this == LedgerDirection.debit;

  static LedgerDirection fromWire(Object? value) {
    return value == LedgerDirection.credit.wireValue
        ? LedgerDirection.credit
        : LedgerDirection.debit;
  }
}

enum LedgerDepartment {
  bakery('bakery', 'Bakery'),
  drinks('drinks', 'Drinks');

  const LedgerDepartment(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static LedgerDepartment? fromWire(Object? value) {
    for (final department in LedgerDepartment.values) {
      if (department.wireValue == value) {
        return department;
      }
    }
    return null;
  }
}

double _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? 0;
  }
  return 0;
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

DateTime? _asDate(Object? value) {
  if (value is String) {
    return DateTime.tryParse(value);
  }
  return null;
}

String _money(double value) => 'ETB ${value.toStringAsFixed(2)}';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String formatLedgerDate(DateTime? value, {String nullLabel = 'Unknown date'}) {
  if (value == null) {
    return nullLabel;
  }
  final local = value.toLocal();
  return '${local.year}-${_twoDigits(local.month)}-${_twoDigits(local.day)} '
      '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

String _formatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  return value
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

class LedgerTransactionItem {
  const LedgerTransactionItem({
    required this.productName,
    required this.unitOfMeasure,
    required this.unitPrice,
    required this.quantityIssued,
    required this.lineTotal,
  });

  final String productName;
  final String unitOfMeasure;
  final double unitPrice;
  final double quantityIssued;
  final double lineTotal;

  String get quantityLabel =>
      '${_formatQuantity(quantityIssued)} $unitOfMeasure'.trim();

  factory LedgerTransactionItem.fromJson(Map<String, dynamic> json) {
    return LedgerTransactionItem(
      productName: (json['productName'] as String?) ?? 'Unknown product',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      unitPrice: _asDouble(json['unitPrice']),
      quantityIssued: _asDouble(json['quantityIssued']),
      lineTotal: _asDouble(json['lineTotal']),
    );
  }
}

class LedgerTransaction {
  const LedgerTransaction({
    required this.id,
    required this.waiterId,
    required this.waiterName,
    required this.entryType,
    required this.direction,
    required this.amount,
    required this.currency,
    required this.department,
    required this.sourceType,
    required this.sourceReference,
    required this.orderId,
    required this.orderNumber,
    required this.fulfillmentId,
    required this.issueId,
    required this.relatedEntryId,
    required this.description,
    required this.recordedById,
    required this.recordedByName,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String waiterId;
  final String? waiterName;
  final LedgerEntryType entryType;
  final LedgerDirection direction;
  final double amount;
  final String currency;
  final LedgerDepartment? department;
  final String sourceType;
  final String sourceReference;
  final String? orderId;
  final String? orderNumber;
  final String? fulfillmentId;
  final String? issueId;
  final String? relatedEntryId;
  final String description;
  final String recordedById;
  final String? recordedByName;
  final DateTime? createdAt;
  final List<LedgerTransactionItem> items;

  bool get isDebit => direction.isDebit;

  String get amountLabel => _money(amount);

  String get signedAmountLabel => '${isDebit ? '+' : '-'}${_money(amount)}';

  String get departmentLabel => department?.label ?? 'Account';

  String get dateLabel => formatLedgerDate(createdAt);

  String get itemsSummary => items.isEmpty
      ? ''
      : items
            .map((item) => '${item.quantityLabel} ${item.productName}')
            .join(', ');

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return LedgerTransaction(
      id: (json['id'] as String?) ?? '',
      waiterId: (json['waiterId'] as String?) ?? '',
      waiterName: json['waiterName'] as String?,
      entryType: LedgerEntryType.fromWire(json['entryType']),
      direction: LedgerDirection.fromWire(json['direction']),
      amount: _asDouble(json['amount']),
      currency: (json['currency'] as String?) ?? 'ETB',
      department: LedgerDepartment.fromWire(json['department']),
      sourceType: (json['sourceType'] as String?) ?? 'ledger',
      sourceReference: (json['sourceReference'] as String?) ?? '',
      orderId: json['orderId'] as String?,
      orderNumber: json['orderNumber'] as String?,
      fulfillmentId: json['fulfillmentId'] as String?,
      issueId: json['issueId'] as String?,
      relatedEntryId: json['relatedEntryId'] as String?,
      description: (json['description'] as String?) ?? 'Ledger entry',
      recordedById: (json['recordedById'] as String?) ?? '',
      recordedByName: json['recordedByName'] as String?,
      createdAt: _asDate(json['createdAt']),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(LedgerTransactionItem.fromJson)
                .toList(growable: false)
          : const <LedgerTransactionItem>[],
    );
  }
}

class WaiterAccount {
  const WaiterAccount({
    required this.waiterId,
    required this.waiterName,
    required this.isActive,
    required this.currency,
    required this.totalDebits,
    required this.totalCredits,
    required this.outstandingBalance,
    required this.bakeryDebits,
    required this.bakeryCredits,
    required this.bakeryOutstanding,
    required this.drinksDebits,
    required this.drinksCredits,
    required this.drinksOutstanding,
    required this.entryCount,
    required this.lastEntryAt,
  });

  final String waiterId;
  final String waiterName;
  final bool isActive;
  final String currency;
  final double totalDebits;
  final double totalCredits;
  final double outstandingBalance;
  final double bakeryDebits;
  final double bakeryCredits;
  final double bakeryOutstanding;
  final double drinksDebits;
  final double drinksCredits;
  final double drinksOutstanding;
  final int entryCount;
  final DateTime? lastEntryAt;

  String get outstandingLabel => _money(outstandingBalance);

  String get bakeryOutstandingLabel => _money(bakeryOutstanding);

  String get drinksOutstandingLabel => _money(drinksOutstanding);

  String get totalDebitsLabel => _money(totalDebits);

  String get totalCreditsLabel => _money(totalCredits);

  String get lastEntryLabel =>
      formatLedgerDate(lastEntryAt, nullLabel: 'No transactions yet');

  bool get hasOutstanding => outstandingBalance > 0;

  factory WaiterAccount.fromJson(Map<String, dynamic> json) {
    return WaiterAccount(
      waiterId: (json['waiterId'] as String?) ?? '',
      waiterName: (json['waiterName'] as String?) ?? 'Waiter',
      isActive: json['isActive'] as bool? ?? true,
      currency: (json['currency'] as String?) ?? 'ETB',
      totalDebits: _asDouble(json['totalDebits']),
      totalCredits: _asDouble(json['totalCredits']),
      outstandingBalance: _asDouble(json['outstandingBalance']),
      bakeryDebits: _asDouble(json['bakeryDebits']),
      bakeryCredits: _asDouble(json['bakeryCredits']),
      bakeryOutstanding: _asDouble(json['bakeryOutstanding']),
      drinksDebits: _asDouble(json['drinksDebits']),
      drinksCredits: _asDouble(json['drinksCredits']),
      drinksOutstanding: _asDouble(json['drinksOutstanding']),
      entryCount: _asInt(json['entryCount']),
      lastEntryAt: _asDate(json['lastEntryAt']),
    );
  }
}

class WaiterAccountTotals {
  const WaiterAccountTotals({
    required this.totalWaiters,
    required this.activeWaiters,
    required this.totalOutstanding,
    required this.totalBakeryOutstanding,
    required this.totalDrinksOutstanding,
    required this.currency,
  });

  final int totalWaiters;
  final int activeWaiters;
  final double totalOutstanding;
  final double totalBakeryOutstanding;
  final double totalDrinksOutstanding;
  final String currency;

  String get totalOutstandingLabel => _money(totalOutstanding);

  String get totalBakeryOutstandingLabel => _money(totalBakeryOutstanding);

  String get totalDrinksOutstandingLabel => _money(totalDrinksOutstanding);

  factory WaiterAccountTotals.fromJson(Map<String, dynamic> json) {
    return WaiterAccountTotals(
      totalWaiters: _asInt(json['totalWaiters']),
      activeWaiters: _asInt(json['activeWaiters']),
      totalOutstanding: _asDouble(json['totalOutstanding']),
      totalBakeryOutstanding: _asDouble(json['totalBakeryOutstanding']),
      totalDrinksOutstanding: _asDouble(json['totalDrinksOutstanding']),
      currency: (json['currency'] as String?) ?? 'ETB',
    );
  }
}

class WaiterAccountDetail {
  const WaiterAccountDetail({
    required this.account,
    required this.recentTransactions,
  });

  final WaiterAccount account;
  final List<LedgerTransaction> recentTransactions;

  factory WaiterAccountDetail.fromJson(Map<String, dynamic> json) {
    final rawAccount = json['account'];
    final rawRecent = json['recentTransactions'];
    return WaiterAccountDetail(
      account: rawAccount is Map<String, dynamic>
          ? WaiterAccount.fromJson(rawAccount)
          : const WaiterAccount(
              waiterId: '',
              waiterName: 'Waiter',
              isActive: true,
              currency: 'ETB',
              totalDebits: 0,
              totalCredits: 0,
              outstandingBalance: 0,
              bakeryDebits: 0,
              bakeryCredits: 0,
              bakeryOutstanding: 0,
              drinksDebits: 0,
              drinksCredits: 0,
              drinksOutstanding: 0,
              entryCount: 0,
              lastEntryAt: null,
            ),
      recentTransactions: rawRecent is List
          ? rawRecent
                .whereType<Map<String, dynamic>>()
                .map(LedgerTransaction.fromJson)
                .toList(growable: false)
          : const <LedgerTransaction>[],
    );
  }
}

class WaiterAccountPage {
  const WaiterAccountPage({
    required this.accounts,
    required this.totals,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<WaiterAccount> accounts;
  final WaiterAccountTotals totals;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory WaiterAccountPage.fromJson(Map<String, dynamic> json) {
    final rawAccounts = json['accounts'];
    final rawTotals = json['totals'];
    final rawPagination = json['pagination'];
    final pagination = rawPagination is Map<String, dynamic>
        ? rawPagination
        : const <String, dynamic>{};
    return WaiterAccountPage(
      accounts: rawAccounts is List
          ? rawAccounts
                .whereType<Map<String, dynamic>>()
                .map(WaiterAccount.fromJson)
                .toList(growable: false)
          : const <WaiterAccount>[],
      totals: rawTotals is Map<String, dynamic>
          ? WaiterAccountTotals.fromJson(rawTotals)
          : const WaiterAccountTotals(
              totalWaiters: 0,
              activeWaiters: 0,
              totalOutstanding: 0,
              totalBakeryOutstanding: 0,
              totalDrinksOutstanding: 0,
              currency: 'ETB',
            ),
      page: _asInt(pagination['page']),
      pageSize: _asInt(pagination['pageSize']),
      total: _asInt(pagination['total']),
      totalPages: _asInt(pagination['totalPages']),
    );
  }
}

class LedgerTransactionPage {
  const LedgerTransactionPage({
    required this.transactions,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<LedgerTransaction> transactions;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory LedgerTransactionPage.fromJson(Map<String, dynamic> json) {
    final rawTransactions = json['transactions'];
    final rawPagination = json['pagination'];
    final pagination = rawPagination is Map<String, dynamic>
        ? rawPagination
        : const <String, dynamic>{};
    return LedgerTransactionPage(
      transactions: rawTransactions is List
          ? rawTransactions
                .whereType<Map<String, dynamic>>()
                .map(LedgerTransaction.fromJson)
                .toList(growable: false)
          : const <LedgerTransaction>[],
      page: _asInt(pagination['page']),
      pageSize: _asInt(pagination['pageSize']),
      total: _asInt(pagination['total']),
      totalPages: _asInt(pagination['totalPages']),
    );
  }
}

class LedgerTransactionsQuery {
  const LedgerTransactionsQuery({
    this.department,
    this.entryType,
    this.from,
    this.to,
    this.page = 1,
    this.pageSize = 20,
  });

  final LedgerDepartment? department;
  final LedgerEntryType? entryType;
  final DateTime? from;
  final DateTime? to;
  final int page;
  final int pageSize;

  bool get hasFilters =>
      department != null || entryType != null || from != null || to != null;

  Map<String, String> toQueryParameters() {
    return {
      if (department != null) 'department': department!.wireValue,
      if (entryType != null) 'entryType': entryType!.wireValue,
      if (from != null) 'from': from!.toUtc().toIso8601String(),
      if (to != null) 'to': to!.toUtc().toIso8601String(),
      'page': '$page',
      'pageSize': '$pageSize',
    };
  }

  @override
  bool operator ==(Object other) {
    return other is LedgerTransactionsQuery &&
        other.department == department &&
        other.entryType == entryType &&
        other.from == from &&
        other.to == to &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode =>
      Object.hash(department, entryType, from, to, page, pageSize);
}

class WaiterAccountListQuery {
  const WaiterAccountListQuery({
    this.search,
    this.includeInactive = true,
    this.page = 1,
    this.pageSize = 20,
  });

  final String? search;
  final bool includeInactive;
  final int page;
  final int pageSize;

  Map<String, String> toQueryParameters() {
    final trimmed = search?.trim();
    return {
      if (trimmed != null && trimmed.isNotEmpty) 'search': trimmed,
      'includeInactive': '$includeInactive',
      'page': '$page',
      'pageSize': '$pageSize',
    };
  }

  @override
  bool operator ==(Object other) {
    return other is WaiterAccountListQuery &&
        other.search == search &&
        other.includeInactive == includeInactive &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(search, includeInactive, page, pageSize);
}

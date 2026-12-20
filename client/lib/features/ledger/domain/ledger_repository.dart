import 'ledger_models.dart';

abstract class LedgerRepository {
  bool get isConfigured;

  Future<WaiterAccountDetail> getMyAccount();

  Future<LedgerTransactionPage> getMyTransactions(
    LedgerTransactionsQuery query,
  );

  Future<WaiterAccountPage> listAccounts(WaiterAccountListQuery query);

  Future<WaiterAccountDetail> getAccount(String waiterId);

  Future<LedgerTransactionPage> listTransactionsForWaiter(
    String waiterId,
    LedgerTransactionsQuery query,
  );
}

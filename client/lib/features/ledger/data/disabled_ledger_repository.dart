import '../../auth/domain/auth_failures.dart';
import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';

class DisabledLedgerRepository implements LedgerRepository {
  const DisabledLedgerRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<WaiterAccountDetail> getMyAccount() async => _disabled();

  @override
  Future<LedgerTransactionPage> getMyTransactions(
    LedgerTransactionsQuery query,
  ) async => _disabled();

  @override
  Future<WaiterAccountPage> listAccounts(WaiterAccountListQuery query) async =>
      _disabled();

  @override
  Future<WaiterAccountDetail> getAccount(String waiterId) async => _disabled();

  @override
  Future<LedgerTransactionPage> listTransactionsForWaiter(
    String waiterId,
    LedgerTransactionsQuery query,
  ) async => _disabled();
}

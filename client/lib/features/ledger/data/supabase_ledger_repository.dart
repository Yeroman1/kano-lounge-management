import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';

class SupabaseLedgerRepository implements LedgerRepository {
  SupabaseLedgerRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<WaiterAccountDetail> getMyAccount() async {
    final payload = await _api.get('/waiter-accounts/me');
    return _parseDetail(payload);
  }

  @override
  Future<LedgerTransactionPage> getMyTransactions(
    LedgerTransactionsQuery query,
  ) async {
    final uri = Uri(
      path: '/waiter-accounts/me/transactions',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return LedgerTransactionPage.fromJson(payload);
  }

  @override
  Future<WaiterAccountPage> listAccounts(WaiterAccountListQuery query) async {
    final uri = Uri(
      path: '/waiter-accounts',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return WaiterAccountPage.fromJson(payload);
  }

  @override
  Future<WaiterAccountDetail> getAccount(String waiterId) async {
    final payload = await _api.get('/waiter-accounts/$waiterId');
    return _parseDetail(payload);
  }

  @override
  Future<LedgerTransactionPage> listTransactionsForWaiter(
    String waiterId,
    LedgerTransactionsQuery query,
  ) async {
    final uri = Uri(
      path: '/waiter-accounts/$waiterId/transactions',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return LedgerTransactionPage.fromJson(payload);
  }

  WaiterAccountDetail _parseDetail(Map<String, dynamic> payload) {
    final account = payload['account'];
    if (account is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected waiter account response.',
        code: 'LEDGER_PARSE_FAILED',
      );
    }
    return WaiterAccountDetail.fromJson(payload);
  }
}

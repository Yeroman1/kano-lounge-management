import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/core/errors/app_exception.dart';
import 'package:kano_lounge_client/features/ledger/application/ledger_providers.dart';
import 'package:kano_lounge_client/features/ledger/domain/ledger_models.dart';
import 'package:kano_lounge_client/features/ledger/presentation/waiter_account_screen.dart';

import '../support/ledger_fakes.dart';

Future<FakeLedgerRepository> _pumpWaiterAccount(
  WidgetTester tester,
  FakeLedgerRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [ledgerRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: WaiterAccountScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

void main() {
  testWidgets('shows balance summary and transaction history', (tester) async {
    final repository = FakeLedgerRepository(
      myAccount: testWaiterAccountDetail(
        account: testWaiterAccount(outstandingBalance: 120.5),
        recentTransactions: [testLedgerTransaction()],
      ),
    );

    await _pumpWaiterAccount(tester, repository);

    expect(find.text('Transaction history'), findsOneWidget);
    expect(find.text('Amina Yusuf'), findsOneWidget);
    expect(find.text('ETB 120.50'), findsWidgets);
    expect(find.text('Bakery outstanding'), findsOneWidget);
    expect(find.text('Drinks outstanding'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Issued bakery items'), 300);
    expect(find.text('Issued bakery items'), findsOneWidget);
    expect(find.text('+ETB 120.50'), findsOneWidget);
  });

  testWidgets('filters reset pagination and pass department to repository', (
    tester,
  ) async {
    final repository = FakeLedgerRepository(
      myTransactions: List.generate(
        25,
        (index) =>
            testLedgerTransaction(id: 'entry-$index', amount: 10.0 + index),
      ),
    );

    await _pumpWaiterAccount(tester, repository);

    await tester.scrollUntilVisible(find.text('Page 1 of 2'), 300);
    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 of 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(repository.lastMyTransactionsQuery?.page, 2);
    expect(find.text('Page 2 of 2'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Bakery'),
      -300,
    );
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Bakery'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bakery'));
    await tester.pumpAndSettle();

    expect(
      repository.lastMyTransactionsQuery?.department,
      LedgerDepartment.bakery,
    );
    expect(repository.lastMyTransactionsQuery?.page, 1);
  });

  testWidgets('shows an actionable error state when the account fails', (
    tester,
  ) async {
    final repository = _FailingLedgerRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [ledgerRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: WaiterAccountScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to load ledger data.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

class _FailingLedgerRepository extends FakeLedgerRepository {
  @override
  Future<WaiterAccountDetail> getMyAccount() async {
    throw const AppException('Unable to load ledger data.');
  }
}

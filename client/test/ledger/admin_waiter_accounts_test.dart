import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/features/ledger/application/ledger_providers.dart';
import 'package:kano_lounge_client/features/ledger/presentation/admin_waiter_account_detail_screen.dart';
import 'package:kano_lounge_client/features/ledger/presentation/admin_waiter_accounts_screen.dart';

import '../support/ledger_fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeLedgerRepository repository,
  Widget screen,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [ledgerRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists waiter balances and aggregate totals', (tester) async {
    final repository = FakeLedgerRepository(
      accounts: [
        testWaiterAccount(
          waiterId: 'waiter-1',
          waiterName: 'Amina Yusuf',
          outstandingBalance: 120.5,
          bakeryOutstanding: 100,
          drinksOutstanding: 20.5,
        ),
        testWaiterAccount(
          waiterId: 'waiter-2',
          waiterName: 'Bereket Tesfaye',
          outstandingBalance: 80,
          bakeryOutstanding: 50,
          drinksOutstanding: 30,
          isActive: false,
        ),
      ],
    );

    await _pump(tester, repository, const AdminWaiterAccountsScreen());

    expect(find.text('Waiter accounts'), findsNWidgets(2));
    expect(find.text('Amina Yusuf'), findsOneWidget);
    expect(find.text('Bereket Tesfaye'), findsOneWidget);
    expect(find.text('ETB 200.50'), findsOneWidget);
    expect(find.text('2 active of 2 waiters'), findsNothing);
    expect(find.text('1 active of 2 waiters'), findsOneWidget);
    expect(find.text('Include inactive waiters'), findsOneWidget);
  });

  testWidgets('search debounces and sends the search query', (tester) async {
    final repository = FakeLedgerRepository(
      accounts: [
        testWaiterAccount(waiterId: 'waiter-1', waiterName: 'Amina Yusuf'),
        testWaiterAccount(waiterId: 'waiter-2', waiterName: 'Bereket Tesfaye'),
      ],
    );

    await _pump(tester, repository, const AdminWaiterAccountsScreen());

    await tester.enterText(find.byType(TextField), 'Bereket');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(repository.lastAccountsQuery?.search, 'Bereket');
    expect(find.text('Bereket Tesfaye'), findsOneWidget);
    expect(find.text('Amina Yusuf'), findsNothing);
  });

  testWidgets('detail screen loads account and waiter transactions', (
    tester,
  ) async {
    final repository = FakeLedgerRepository(
      accounts: [testWaiterAccount(waiterId: 'waiter-1')],
      transactionsByWaiter: {
        'waiter-1': [
          testLedgerTransaction(
            waiterId: 'waiter-1',
            description: 'Issued drinks items',
            department: null,
          ),
        ],
      },
    );

    await _pump(
      tester,
      repository,
      const AdminWaiterAccountDetailScreen(waiterId: 'waiter-1'),
    );

    expect(find.text('Waiter account'), findsNWidgets(2));
    expect(find.text('Amina Yusuf'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Issued drinks items'), 300);
    expect(find.text('Issued drinks items'), findsOneWidget);
    expect(repository.lastWaiterTransactionsId, 'waiter-1');
  });
}

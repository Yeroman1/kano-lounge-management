import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/core/constants/app_constants.dart';

void main() {
  testWidgets('KanoApp renders foundation startup screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.appName), findsAtLeastNWidgets(1));
    expect(find.text(AppConstants.appSubtitle), findsOneWidget);
  });
}

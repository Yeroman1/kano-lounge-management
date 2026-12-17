import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/core/constants/app_constants.dart';

void main() {
  testWidgets(
    'unconfigured app boots to the login screen with a configuration notice',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: KanoApp()));
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.appName), findsAtLeastNWidgets(1));
      expect(find.text('Sign in to your workspace'), findsOneWidget);
      expect(
        find.textContaining('Authentication is not configured in this build.'),
        findsOneWidget,
      );
    },
  );
}

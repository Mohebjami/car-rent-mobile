import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/account/auth.dart';
import 'package:roadora/features/fleet/home.dart';
import 'package:roadora/main.dart' show NojoomRent;
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show TestApi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home opens while Firebase is pending with invalid settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'lang': 5, 'theme': true});
    final firebase = Completer<bool>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(TestApi(null)),
          firebaseReadyProvider.overrideWith((_) => firebase.future),
        ],
        child: const NojoomRent(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Home), findsOneWidget);
    expect(find.text('Hello, Sara'), findsOneWidget);
    expect(firebase.isCompleted, isFalse);
    firebase.complete(false);
    await tester.pumpAndSettle();
  });

  test(
    'Settings changed during startup take priority over saved values',
    () async {
      SharedPreferences.setMockInitialValues({'lang': 'fa', 'city': 'Herat'});
      final container = ProviderContainer(
        overrides: [apiProvider.overrideWithValue(TestApi(null))],
      );
      addTearDown(container.dispose);
      container.read(preferencesProvider.notifier).set('city', 'Kabul');
      final store = await SharedPreferences.getInstance();
      await container.pump();
      expect(container.read(preferencesProvider)['lang'], 'fa');
      expect(container.read(preferencesProvider)['city'], 'Kabul');
      expect(store.getString('city'), 'Kabul');
    },
  );
}

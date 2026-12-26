import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/account/verification_badge.dart';
import 'package:roadora/features/fleet/filters.dart';
import 'package:roadora/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show TestApi, car;

class _Api extends TestApi {
  _Api(super.prefs);
  String status = 'pending';
  int checks = 0;
  final alerts = <Json>[];

  void notify(int id, String body) {
    alerts.insert(0, {
      'id': id,
      'body': body,
      'created_at': '2026-12-26T10:00:00Z',
    });
  }

  @override
  Future<Json> get(String path) async {
    if (path == 'me') {
      return {
        ...await super.get(path),
        'role': 'owner',
        'verification_status': status,
        'identity_uploaded': true,
        'phone': '+93701234567',
      };
    }
    if (path == 'alerts') {
      checks++;
      return {'data': List<Json>.of(alerts)};
    }
    if (path == 'catalog') {
      return {
        ...await super.get(path),
        'vehicles': [
          car,
          {
            ...car,
            'id': 2,
            'brand': 'Toyota',
            'model': 'Corolla',
            'transmission': 'Manual',
            'fuel': 'Hybrid',
            'available': false,
            'daily': 100000,
          },
        ],
      };
    }
    return super.get(path);
  }
}

Future<_Api> _start(WidgetTester tester, {bool dark = false}) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'theme': dark ? 'dark' : 'light'});
  final api = _Api(await SharedPreferences.getInstance());
  router.go('/');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      child: const NojoomRent(),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('All four badges include a distinct status icon', (tester) async {
    for (final (status, text, icon) in [
      ('verified', 'Verified', Icons.verified_rounded),
      ('pending', 'Pending', Icons.schedule_rounded),
      ('rejected', 'Reject', Icons.cancel_rounded),
      ('unverified', 'Un Verified', Icons.shield_outlined),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VerificationBadge({'verification_status': status}),
          ),
        ),
      );
      expect(find.text(text), findsOneWidget);
      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets(
    'Profile shows only a badge and owner upload remains in Edit profile',
    (tester) async {
      await _start(tester);
      router.go('/profile');
      await tester.pumpAndSettle();
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Verification documents'), findsNothing);
      expect(find.text('Replace ID / Passport'), findsNothing);
      await tester.tap(find.text('Sara Smith'));
      await tester.pumpAndSettle();
      expect(find.text('Replace ID / Passport'), findsOneWidget);
    },
  );

  testWidgets(
    'Filters update the result count, constrain models and apply an unavailable car',
    (tester) async {
      await _start(tester, dark: true);
      router.go('/explore?filters');
      await tester.pumpAndSettle();
      final sheet = find.byType(FleetFilters);
      final menus = find.descendant(
        of: sheet,
        matching: find.byType(DropdownButton<String>),
      );
      expect(find.widgetWithText(FilledButton, '2'), findsOneWidget);
      await tester.tap(menus.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toyota').last);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, '1'), findsOneWidget);
      final models = tester.widget<DropdownButton<String>>(menus.at(1)).items!;
      expect(models.map((item) => item.value), [null, 'Corolla']);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Available'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Available'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, '0'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Unavailable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show cars'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.text('Toyota Corolla'), findsOneWidget);
      expect(find.text('BMW M5'), findsNothing);
    },
  );

  testWidgets(
    'New alerts show once, refresh verification and clear the badge when viewed',
    (tester) async {
      final api = await _start(tester);
      const message = 'Your owner account has been verified.';
      api.status = 'verified';
      api.notify(21, message);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      expect(find.text('Verification'), findsOneWidget);
      expect(api.prefs!.getInt('alerts.seen.5'), 21);
      await tester.tap(find.text(message));
      await tester.pumpAndSettle();
      expect(find.text('Verified'), findsOneWidget);
      expect(find.widgetWithText(Badge, '1'), findsNothing);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    },
  );

  testWidgets('Polling pauses in background and catches up after resume', (
    tester,
  ) async {
    final api = await _start(tester);
    final initial = api.checks;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    api.notify(22, 'Your car is ready');
    await tester.pump(const Duration(seconds: 31));
    expect(api.checks, initial);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Your car is ready'), findsOneWidget);
  });

  testWidgets(
    'Opening the inbox refreshes immediately without a second banner',
    (tester) async {
      final api = await _start(tester);
      api.notify(31, 'New arrival');
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('New arrival'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(api.prefs!.getInt('alerts.seen.5'), 31);
      api.notify(32, 'Another arrival');
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Another arrival'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(api.prefs!.getInt('alerts.seen.5'), 32);
    },
  );
}

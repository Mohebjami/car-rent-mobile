import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/fleet/home.dart';
import 'package:roadora/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show TestApi, car;

class MarketplaceApi extends TestApi {
  MarketplaceApi(super.prefs);
  Json? ownerReview;
  final messages = <Json>[];
  final timestamp = DateTime.now().toUtc().toIso8601String();

  @override
  Future<Json> get(String path) async {
    switch (path) {
      case 'catalog':
        return {
          ...await super.get(path),
          'vehicles': [
            {
              ...car,
              'owner_id': 7,
              'owner_name': 'Ali',
              'problems': 'Radio needs repair',
            },
          ],
          'ads': [
            {
              'image': '/api/v1/ads/1/image',
              'title': 'Herat weekend',
              'subtitle': 'Friday special',
              'code': 'DRIVE20',
            },
          ],
        };
      case 'vehicles/1/reviews':
        return {
          'data': <Json>[],
          'owner_reviews': [
            {'name': 'Jamal', 'body': 'Easy handover', 'rating': 5},
          ],
        };
      case 'alerts':
        return {
          'data': [
            {
              'body': 'Booking #13 · collect · confirmed',
              'created_at': timestamp,
            },
            {
              'body': 'New message about BMW M5.',
              'created_at': timestamp,
              'inquiry': '1/5',
            },
            {'body': 'Hello customers', 'created_at': timestamp},
          ],
        };
      case 'inquiries/1/5/messages':
        return {'data': messages, 'contact': 'Ali', 'vehicle': 'BMW M5'};
      case 'bookings/13':
        return {
          'data': {
            'id': 13,
            'user_id': 5,
            'vehicle': car,
            'status': 'completed',
            'payment': 'paid',
            'method': 'cash',
            'customer': 'Sara',
            'start': '2026-01-01T12:00:00Z',
            'end': '2026-01-03T12:00:00Z',
            'pickup': 'Airport',
            'dropoff': 'Hotel',
            'extension_due': 0,
            'deposit_status': 'released',
            'quote': {
              'days': 2,
              'rental': 28000,
              'extras': {},
              'discount': 0,
              'deposit': 50000,
              'total': 78000,
            },
          },
          'reviewed': true,
          'owner_reviewed': ownerReview != null,
        };
      default:
        return super.get(path);
    }
  }

  @override
  Future<Json> post(String path, [Object? data]) async {
    if (path == 'inquiries/1/5/messages') {
      messages.add({...data as Json, 'user_id': 5, 'created_at': timestamp});
      return get(path);
    }
    if (path == 'bookings/13/owner-review') {
      ownerReview = data as Json;
      return {'ok': true};
    }
    return super.post(path, data);
  }
}

Future<MarketplaceApi> loadApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 2350);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final api = MarketplaceApi(await SharedPreferences.getInstance());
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
  test('Registration and catalog use the public versioned API', () async {
    SharedPreferences.setMockInitialValues({});
    final api = RentalApi(await SharedPreferences.getInstance());
    final base = Uri.parse(api.dio.options.baseUrl);
    expect(
      base.resolve('register').toString(),
      'https://api.nojoomrentacar.com/api/v1/register',
    );
    expect(
      base.resolve('catalog').toString(),
      'https://api.nojoomrentacar.com/api/v1/catalog',
    );
  });

  testWidgets(
    'Ad overlay links to a valid promotion, image-only ad stays clear',
    (tester) async {
      final api = await loadApp(tester);
      expect(find.text('Herat weekend'), findsOneWidget);
      expect(find.text('Friday special'), findsOneWidget);
      await tester.tap(find.text('Use DRIVE20').first);
      await tester.pumpAndSettle();
      expect(api.prefs!.getString('code'), 'DRIVE20');
      router.go('/');
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        const ProviderScope(
          key: ValueKey('image-only'),
          child: MaterialApp(home: AdBanner({'image': '/api/v1/ads/2/image'})),
        ),
      );
      expect(find.byType(Picture), findsOneWidget);
      expect(find.byType(Text), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    },
  );
  testWidgets('Car problems and owner feedback appear before starting a chat', (
    tester,
  ) async {
    final api = await loadApp(tester);
    router.push('/vehicle/1');
    await tester.pumpAndSettle();
    expect(find.text('Radio needs repair'), findsOneWidget);
    expect(find.text('Owner reviews'), findsOneWidget);
    expect(find.text('Easy handover'), findsOneWidget);
    await tester.tap(find.text('Message owner'));
    await tester.pumpAndSettle();
    expect(find.text('Ali'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Available on Friday?');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(api.messages.single['body'], 'Available on Friday?');
    expect(find.text('Available on Friday?'), findsOneWidget);
    router.go('/');
    await tester.pumpAndSettle();
  });
  testWidgets('Notifications group by day and filter actionable messages', (
    tester,
  ) async {
    await loadApp(tester);
    tester.view.physicalSize = const Size(340, 720);
    router.push('/alerts');
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Booking #13 · Payment received'), findsOneWidget);
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    expect(find.text('Hello customers'), findsNothing);
    await tester.tap(find.text('New message about BMW M5.'));
    await tester.pumpAndSettle();
    expect(find.text('Ali'), findsOneWidget);
    router.go('/');
    await tester.pumpAndSettle();
  });
  testWidgets('Completed trip accepts an owner review after a vehicle review', (
    tester,
  ) async {
    final api = await loadApp(tester);
    router.push('/booking/13');
    await tester.pumpAndSettle();
    expect(find.text('Post review'), findsNothing);
    await tester.tap(find.byTooltip('4 / 5'));
    await tester.enterText(find.byType(TextField), 'Helpful owner');
    await tester.tap(find.text('Post owner review'));
    await tester.pumpAndSettle();
    expect(api.ownerReview, {'rating': 4, 'body': 'Helpful owner'});
    expect(find.text('Post owner review'), findsNothing);
    router.go('/');
    await tester.pumpAndSettle();
  });
}

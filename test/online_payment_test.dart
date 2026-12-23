import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/booking/online_payment.dart';
import 'package:roadora/features/booking/trips.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PaymentApi extends RentalApi {
  PaymentApi(super.prefs) {
    token = 'test';
    device = 'device';
  }

  int viewer = 1;
  final requests = <String>[];
  String checkoutUrl =
      'https://api.nojoomrentacar.com/checkout/hesabpay/test?signature=test';
  final booking = <String, dynamic>{
    'id': 9,
    'method': 'hesabpay',
    'user_id': 1,
    'customer': 'Sam',
    'vehicle': {
      'id': 2,
      'brand': 'BMW',
      'model': 'M5',
      'images': ['/test.jpg'],
    },
    'payment': 'unpaid',
    'status': 'pending',
    'created_at': DateTime.now().toUtc().toIso8601String(),
    'start': DateTime.now()
        .add(const Duration(hours: 2))
        .toUtc()
        .toIso8601String(),
    'end': DateTime.now()
        .add(const Duration(days: 2))
        .toUtc()
        .toIso8601String(),
    'pickup': 'Office entrance',
    'dropoff': 'Return entrance',
    'deposit_status': 'unpaid',
    'extension_due': 0,
    'quote': {
      'days': 2,
      'total': 30000,
      'deposit': 10000,
      'rental': 20000,
      'usd_total': 450,
      'discount': 0,
      'extras': <String, dynamic>{},
    },
  };

  @override
  Future<Json> get(String path) async => switch (path) {
    'me' => {'id': viewer, 'role': viewer == 1 ? 'customer' : 'owner'},
    'bookings/9' => {
      'data': {...booking},
      'transactions': [],
    },
    'catalog' => {
      'currencies': {'AFN': 1},
    },
    _ => {'data': []},
  };

  @override
  Future<Json> post(String path, [Object? data]) async {
    expect(data, isNull);
    requests.add(path);
    return {'url': checkoutUrl};
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));
  late PaymentApi api;
  late List<Uri> opened;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = PaymentApi(await SharedPreferences.getInstance());
    opened = [];
  });

  Future<void> showTrip(WidgetTester tester, {bool launch = true}) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          checkoutBrowserProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: MaterialApp(home: TripDetails(9, true, openPayment: launch)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'new booking opens checkout once and waits for server and approval',
    (tester) async {
      await showTrip(tester);
      expect(api.requests, ['bookings/9/hesabpay']);
      expect(opened.single.toString(), api.checkoutUrl);
      expect(find.text('Pickup locked'), findsOneWidget);
      expect(find.text('Office entrance'), findsNothing);
      expect(find.text('300.00 AFN · HesabPay'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(find.text('Payment received'), findsNothing);
      api.booking['payment'] = 'paid';
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('Payment received'), findsOneWidget);
      expect(find.text('Pay with HesabPay'), findsNothing);
      expect(find.text('Office entrance'), findsNothing);
      api.booking['status'] = 'confirmed';
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.text('Pickup scheduled'), findsOneWidget);
      expect(find.text('Office entrance'), findsOneWidget);
      expect(find.text('Start rental'), findsNothing);
    },
  );

  testWidgets('existing reservation can resume payment without rebooking', (
    tester,
  ) async {
    api.booking['method'] = 'card';
    api.checkoutUrl = 'https://checkout.stripe.com/c/pay/test';
    await showTrip(tester, launch: false);
    expect(opened, isEmpty);
    await tester.tap(find.text('Pay by card'));
    await tester.pumpAndSettle();
    expect(api.requests, ['bookings/9/checkout']);
    expect(opened.single.host, 'checkout.stripe.com');
    expect(find.text('Pickup locked'), findsOneWidget);
  });

  testWidgets('untrusted checkout destination cannot collect card data', (
    tester,
  ) async {
    api.checkoutUrl =
        'https://example.org/checkout/hesabpay/test?signature=test';
    await showTrip(tester);
    expect(opened, isEmpty);
    expect(find.text('Pickup locked'), findsOneWidget);
    expect(find.text('Pay with HesabPay'), findsOneWidget);
  });

  testWidgets('owner cannot start an unpaid rental or pay for the customer', (
    tester,
  ) async {
    api.viewer = 2;
    api.booking['status'] = 'confirmed';
    api.booking['start'] = DateTime.now()
        .subtract(const Duration(minutes: 5))
        .toIso8601String();
    await showTrip(tester);
    expect(api.requests, isEmpty);
    expect(find.text('Start rental'), findsNothing);
    expect(find.text('Pickup locked'), findsOneWidget);
    api.booking['payment'] = 'paid';
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.text('Ready for pickup'), findsOneWidget);
    expect(find.text('Start rental'), findsOneWidget);
  });

  testWidgets('cancelled checkout stays closed and never opens pickup', (
    tester,
  ) async {
    api.booking['status'] = 'cancelled';
    await showTrip(tester);
    expect(api.requests, isEmpty);
    expect(find.text('Office entrance'), findsNothing);
    expect(find.text('Pay with HesabPay'), findsNothing);
    expect(find.text('Ready for pickup'), findsNothing);
  });

  testWidgets('expired checkout cannot be opened', (tester) async {
    api.booking['created_at'] = DateTime.now()
        .subtract(const Duration(minutes: 31))
        .toIso8601String();
    await showTrip(tester);
    expect(opened, isEmpty);
    expect(api.requests, isEmpty);
    expect(find.text('Payment window closed'), findsWidgets);
    expect(find.text('Pay with HesabPay'), findsNothing);
  });
}

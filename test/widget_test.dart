import 'package:country_picker/country_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/fleet/components.dart' show Dates, FleetGrid;
import 'package:roadora/features/fleet/domain.dart';
import 'package:roadora/features/fleet/locations.dart';
import 'package:roadora/features/fleet/pickup.dart';
import 'package:roadora/main.dart';
import 'package:roadora/features/account/auth.dart';
import 'package:roadora/features/account/phone_field.dart';
import 'package:roadora/features/account/profile.dart';
import 'package:roadora/features/fleet/home.dart';
import 'package:roadora/features/owner/dashboard.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:roadora/features/booking/invoice.dart';
import 'package:roadora/features/booking/payment.dart';
import 'package:shared_preferences/shared_preferences.dart';

final car = <String, dynamic>{
  'id': 1,
  'brand': 'BMW',
  'model': 'M5',
  'category_id': 1,
  'year': 2024,
  'daily': 14000,
  'weekly': 90000,
  'monthly': 300000,
  'deposit': 50000,
  'location': 'Kabul',
  'images': ['/fleet/test.jpg'],
  'available': true,
  'featured': true,
  'rating': 4.8,
  'transmission': 'Automatic',
  'fuel': 'Petrol',
  'seats': 5,
  'features': ['Bluetooth'],
  'description': 'Test drive',
  'busy': [],
  'delivery': true,
};

class TestTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class TestLocation extends GeolocatorPlatform {
  int checks = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async {
    checks++;
    return LocationPermission.whileInUse;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 34.3529,
    longitude: 62.204,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

class TestApi extends RentalApi {
  List<String> selected = [];
  Json? lastQuote;
  bool checkoutOptions = false;
  List<Json> reviews = [];
  TestApi(super.prefs) {
    token = 'test';
    device = 'test-device';
  }
  @override
  Future<Json> get(String path) async => switch (path) {
    'me' => {
      'name': 'Sara Smith',
      'id': 5,
      'email': 'sara@example.org',
      'role': 'customer',
    },
    'favorites' => {'ids': <int>[]},
    'catalog' => {
      'vehicles': [
        {...car, 'location': 'Herat'},
      ],
      if (checkoutOptions) ...{
        'office': {
          'latitude': 34.3529,
          'longitude': 62.204,
          'approximate': true,
          'address': 'Herat Afghanistan, Mojtma Noewardat Afghanistan',
        },
        'payment_methods': [
          {
            'id': 2,
            'type': 'bank',
            'name': 'My bank',
            'instructions': 'Account 123',
          },
          {'id': 3, 'type': 'card', 'name': 'Visa'},
          {'id': 4, 'type': 'hesabpay', 'name': 'HesabPay'},
        ],
      },
      'currencies': {'AFN': 1, 'USD': 66.6667, 'EUR': 75},
      'categories': [
        {'name': 'Sedan', 'id': 1},
      ],
      'promotions': [
        {'title': 'Weekend escape', 'code': 'DRIVE20', 'percent': 20},
      ],
      'services': {
        'driver': 3500,
        'insurance': 1200,
        'child_seat': 500,
        'delivery': 2000,
      },
    },
    _ => {'data': path.endsWith('/reviews') ? reviews : <Json>[]},
  };
  @override
  Future<Json> post(String path, [Object? data]) async {
    if (path == 'quote') {
      lastQuote = data as Json;
      selected = List<String>.from(data['services'] ?? []);
    }
    return {
      'days': 3,
      'usd_total': 1380,
      if (selected.contains('delivery')) 'delivery': {'km': 1.5},
      'total': 92000,
      'rental': 42000,
      'discount': 0,
      'deposit': 50000,
      'extras': {if (selected.contains('delivery')) 'delivery': 3000},
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Shared palette drives the light and dark rental themes', () {
    for (final dark in [false, true]) {
      final theme = rentalTheme(dark, 'en');
      final ink = dark ? AppColors.darkText : AppColors.textColor;
      final surface = dark
          ? AppColors.darkBackground
          : AppColors.backgroundColor;
      expect(theme.scaffoldBackgroundColor, surface);
      expect(theme.colorScheme.onSurface, ink);
      expect(theme.textTheme.bodyMedium?.color, ink);
      expect(theme.textTheme.titleLarge?.color, ink);
      expect(theme.chipTheme.selectedColor, AppColors.mainColor);
      final button = theme.filledButtonTheme.style!;
      expect(button.backgroundColor!.resolve({}), AppColors.mainColor);
      expect(button.foregroundColor!.resolve({}), AppColors.onMainColor);
    }
  });

  test(
    'Available local cars come first and back-to-back bookings are skipped',
    () {
      final start = DateTime.now().toUtc().add(const Duration(days: 2));
      final request = DateTimeRange(
        start: start,
        end: start.add(const Duration(days: 3)),
      );
      String at(int day) => start.add(Duration(days: day)).toIso8601String();
      final booked = {
        ...car,
        'busy': [
          [at(3), at(5)],
          [at(1), at(3)],
          [at(8), at(9)],
        ],
      };
      final remote = {...car, 'location': 'Herat'};
      expect(availableFirst([booked, remote, car], request, city: 'Kabul'), [
        car,
        remote,
        booked,
      ]);
      final alternative = booked.nextOpenPeriod(request)!;
      expect(alternative.start.toUtc(), DateTime.parse(at(5)));
      expect(alternative.duration, request.duration);
      expect(booked.availableFor(alternative), isTrue);
      expect({...car, 'available': false}.nextOpenPeriod(request), isNull);
      expect(
        filterFleet(
          [
            car,
            {...remote, 'featured': false},
          ],
          {'featured': true, 'search': 'm5   BMW'},
          request,
        ),
        [car],
      );
    },
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'en',
    double scale = 1,
    Size size = const Size(320, 590),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'lang': locale});
    final api = TestApi(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          pickupTilesProvider.overrideWith((_) => TestTiles()),
        ],
        child: MaterialApp(
          theme: rentalTheme(locale != 'en', locale),
          supportedLocales: const [Locale('en'), Locale('fa'), Locale('ar')],
          localizationsDelegates: const [
            ...GlobalMaterialLocalizations.delegates,
            CountryLocalizations.delegate,
          ],
          locale: Locale(locale),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Business registration only requires a phone and ID', (
    tester,
  ) async {
    await show(tester, const EditAccount(true));
    expect(find.text('Business name (optional)'), findsOneWidget);
    expect(find.text('Registration number'), findsNothing);
    expect(find.text('ID card or passport'), findsOneWidget);
    expect(find.text('🇦🇫'), findsOneWidget);
    expect(find.text('+93'), findsOneWidget);
    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validate(), isFalse);
    await tester.enterText(find.byType(TextFormField).last, '070 123 4567');
    expect(form.validate(), isTrue);
    expect(
      tester.widget<PhoneField>(find.byType(PhoneField)).phone.text,
      '+93701234567',
    );
  });

  testWidgets('Phone picker searches by country and accepts local numbers', (
    tester,
  ) async {
    final phone = TextEditingController();
    addTearDown(phone.dispose);
    await show(tester, Form(child: PhoneField(phone)));
    await tester.tap(find.text('+93'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'United King');
    await tester.pumpAndSettle();
    await tester.tap(find.text('United Kingdom'));
    await tester.pumpAndSettle();
    expect(find.text('🇬🇧'), findsOneWidget);
    expect(find.text('+44'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '020 7946 0018');
    expect(phone.text, '+442079460018');
    await tester.enterText(find.byType(TextFormField), '+1 202 555 0123');
    await tester.pump();
    expect(phone.text, '+12025550123');
    expect(find.text('+1'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '123');
    expect(phone.text, isEmpty);
    expect(tester.state<FormState>(find.byType(Form)).validate(), isFalse);
  });

  testWidgets('Phone field restores saved numbers and supports Dari digits', (
    tester,
  ) async {
    final phone = TextEditingController(text: '+93701234567');
    addTearDown(phone.dispose);
    await show(tester, PhoneField(phone), locale: 'fa');
    expect(find.text('701234567'), findsOneWidget);
    expect(find.text('+93'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '۰۷۹۱۲۳۴۵۶۷');
    expect(phone.text, '+93791234567');
  });

  testWidgets('Empty local recommendations match Explore, available first', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = TestApi(await SharedPreferences.getInstance());
    final fleet = [
      {...car, 'featured': false, 'location': 'Herat', 'available': false},
      {...car, 'id': 2, 'featured': false, 'location': 'Kabul'},
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          catalogProvider.overrideWith((_) async => {'vehicles': fleet}),
        ],
        child: const NojoomRent(),
      ),
    );
    await tester.pumpAndSettle();
    List<dynamic> ids() => tester
        .widget<FleetGrid>(find.byType(FleetGrid))
        .list
        .map((v) => v['id'])
        .toList();
    expect(ids(), [2, 1]);
    expect(find.text('Search all cities'), findsNothing);
    await tester.tap(find.text('See all').last);
    await tester.pumpAndSettle();
    expect(find.text('2 cars'), findsOneWidget);
    expect(ids(), [2, 1]);
    router.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('Home categories follow availability for the selected dates', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = TestApi(await SharedPreferences.getInstance());
    final sedan = {
      ...car,
      'featured': false,
      'location': 'Herat',
      'busy': [
        ['2027-01-01T00:00Z', '2027-01-04T00:00Z'],
      ],
    };
    final container = ProviderContainer.test(
      overrides: [
        apiProvider.overrideWithValue(api),
        catalogProvider.overrideWith(
          (_) async => {
            'categories': [
              {'id': 1, 'name': 'Sedan'},
              {'id': 2, 'name': 'SUV'},
              {'id': 3, 'name': 'Luxury'},
            ],
            'vehicles': [
              sedan,
              {...sedan, 'id': 2, 'available': false},
              {...sedan, 'id': 3, 'category_id': 2, 'available': false},
            ],
          },
        ),
      ],
    );
    final period = container.read(periodProvider.notifier);
    period.select(
      DateTimeRange(
        start: DateTime.utc(2027, 1, 2),
        end: DateTime.utc(2027, 1, 3),
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NojoomRent(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recommended for you'), findsOneWidget);
    expect(find.byType(Dates), findsNothing);
    expect(find.text('Categories'), findsNothing);
    expect(find.byType(ActionChip), findsNothing);
    expect(tester.widget<FleetGrid>(find.byType(FleetGrid)).list, hasLength(3));

    period.select(
      DateTimeRange(
        start: DateTime.utc(2027, 1, 4),
        end: DateTime.utc(2027, 1, 5),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
    expect(find.byType(ActionChip), findsOneWidget);
    expect(tester.widget<FleetGrid>(find.byType(FleetGrid)).list, [sedan]);
    await tester.tap(find.text('Sedan'));
    await tester.pumpAndSettle();
    expect(find.byType(Dates), findsOneWidget);
    expect(find.text('1 car'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Sedan'))
          .selected,
      isTrue,
    );
    router.go('/');
    await tester.pumpAndSettle();
  });

  for (final (brand, model, logo) in [
    ('BNZ', 'C300', 'mercedes-benz'),
    ('Lexus', 'RX', 'lexus'),
    ('Luxes', 'ES', 'lexus'),
    ('Land Rover', 'Defender', 'land-rover'),
    ('Škoda', 'Octavia', 'skoda'),
    ('VW', 'Polo', 'volkswagen'),
  ]) {
    testWidgets('$brand uses the bundled $logo logo in both brand lists', (
      tester,
    ) async {
      await show(
        tester,
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith(
              (ref) async => {
                'vehicles': [
                  {...car, 'brand': brand, 'model': model},
                ],
              },
            ),
          ],
          child: const Home(),
        ),
      );
      expect(find.text(brand), findsOneWidget);
      final badge = find.descendant(
        of: find.byType(BrandLogo),
        matching: find.byType(Image),
      );
      final provider =
          tester.widget<Image>(badge).image as AssetBundleImageProvider;
      await tester.runAsync(() async {
        final key = await provider.obtainKey(ImageConfiguration.empty);
        expect(key.name, 'assets/brands/$logo.png');
        expect((await key.bundle.load(key.name)).lengthInBytes, isPositive);
      });
      await tester.tap(find.text('See all').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.image(provider),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('A long owner form validates fields above the viewport', (
    tester,
  ) async {
    await show(tester, const Listing(null));
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsWidgets);
    expect(find.text('Select category'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Select category')).dy,
      inInclusiveRange(56.0, 480.0),
    );
    expect(
      tester.getTopLeft(find.byType(TextField).first).dy,
      inInclusiveRange(56.0, 560.0),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sign-in shows the new name and the same emblem as Home', (
    tester,
  ) async {
    await show(tester, const Login());
    expect(find.text('Nojoom rent a car'), findsOneWidget);
    final logo = find.image(const AssetImage('assets/nojoom-emblem.png'));
    expect(logo, findsOneWidget);
    await show(tester, const Home());
    expect(logo, findsOneWidget);
  });

  testWidgets('Password visibility and email survive sign-in mode changes', (
    tester,
  ) async {
    await show(tester, const Login());
    await tester.enterText(find.byType(TextField).first, 'user@example.org');
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('user@example.org'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  for (final locale in ['en', 'fa', 'ar']) {
    testWidgets('Home with scaled text on a narrow screen in $locale', (
      tester,
    ) async {
      await show(tester, const Home(), locale: locale, scale: 1.6);
      await tester.drag(find.byType(ListView).first, const Offset(0, -380));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  test(
    'PDF invoice includes a rental and return transaction for an RTL customer',
    () async {
      final bytes = await invoiceBytes(
        {
          'id': 13,
          'customer': 'احمد',
          'vehicle': car,
          'quote': {
            'days': 3,
            'total': 92000,
            'rental': 42000,
            'deposit': 50000,
            'discount': 0,
            'extras': <String, dynamic>{},
          },
          'extension_due': 0,
          'pickup': 'کابل',
          'dropoff': 'Office',
          'start': '2027-01-01T09:00:00Z',
          'end': '2027-01-04T09:00:00Z',
          'payment': 'paid',
          'deposit_status': 'released',
          'status': 'completed',
        },
        [
          {'id': 1, 'amount': 92000, 'kind': 'payment', 'method': 'cash'},
          {
            'id': 2,
            'amount': -50000,
            'kind': 'deposit_return',
            'method': 'cash',
          },
        ],
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(2000));
    },
  );

  test('Search combines model, price, location and availability', () {
    final dates = DateTimeRange(
      start: DateTime.utc(2027, 1, 1),
      end: DateTime.utc(2027, 1, 4),
    );
    final busy = {
      ...car,
      'busy': [
        ['2027-01-03T00:00Z', '2027-01-08T00:00Z'],
      ],
    };
    final adjacent = {
      ...car,
      'busy': [
        ['2027-01-04T00:00Z', '2027-01-08T00:00Z'],
      ],
    };
    expect(
      filterFleet(
        [adjacent, busy],
        {
          'search': 'bmw m5',
          'location': 'Kabul',
          'max': 14000,
          'available': true,
        },
        dates,
      ),
      [adjacent],
    );
    expect(filterFleet([car], {'min': 14001}, dates), isEmpty);
    expect(filterFleet([car], {'fuel': 'Diesel'}, dates), isEmpty);
  });

  test('Pickup coordinates only restore valid map points', () {
    expect(pickupCoordinates('34.352900, 62.204000'), cities['Herat']);
    for (final address in [
      'Gate 2, Kabul',
      'NaN, 10',
      '91, 0',
      '0, 181',
      '1,2,3',
    ]) {
      expect(pickupCoordinates(address), isNull);
    }
  });

  testWidgets(
    'Device location is opt-in and the pin can be moved before confirmation',
    (tester) async {
      final original = GeolocatorPlatform.instance;
      final location = TestLocation();
      GeolocatorPlatform.instance = location;
      addTearDown(() => GeolocatorPlatform.instance = original);
      final controller = TextEditingController(text: 'Airport');
      addTearDown(controller.dispose);
      await show(tester, PickupLocationField(controller, 'Kabul'));
      await tester.tap(find.byTooltip('Choose on map'));
      await tester.pumpAndSettle();
      expect(location.checks, 0);
      await tester.tap(find.byTooltip('Use my location'));
      await tester.pumpAndSettle();
      expect(location.checks, 1);
      expect(find.text('34.352900, 62.204000'), findsOneWidget);
      await tester.tapAt(
        tester.getCenter(find.byType(FlutterMap)) + const Offset(60, 0),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(controller.text, 'Airport');
      await tester.tap(find.text('Use this location'));
      await tester.pumpAndSettle();
      final point = pickupCoordinates(controller.text)!;
      expect(point.latitude, closeTo(34.3529, 0.000001));
      expect(point.longitude, greaterThan(62.204));
    },
  );

  for (final locale in ['fa', 'ar']) {
    testWidgets('Pickup pin stays in latitude-first order in $locale', (
      tester,
    ) async {
      final controller = TextEditingController(text: '34.555300, 69.207500');
      addTearDown(controller.dispose);
      await show(
        tester,
        PickupLocationField(controller, 'Kabul'),
        locale: locale,
        scale: 1.4,
      );
      final input = find.byType(TextField);
      TextDirection direction() => tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable
          .textDirection;
      expect(direction(), TextDirection.ltr);
      await tester.tap(find.byIcon(Icons.map_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(MarkerLayer), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.enterText(input, 'کابل');
      await tester.pumpAndSettle();
      expect(direction(), TextDirection.rtl);
    });
  }

  testWidgets(
    'Typed and pinned pickups carry through to checkout independently of drop-off',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final api = TestApi(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiProvider.overrideWithValue(api),
            pickupTilesProvider.overrideWith((_) => TestTiles()),
          ],
          child: const NojoomRent(),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/vehicle/1');
      await tester.pumpAndSettle();
      final choose = find.text('Choose on map');
      await tester.scrollUntilVisible(
        choose,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final field = find.byType(PickupLocationField);
      String pickup() =>
          tester.widget<PickupLocationField>(field).controller.text;
      Future<void> book() async {
        await tester.tap(find.text('Book now'));
        await tester.pumpAndSettle();
        expect(find.text('Reserve car'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).at(1))
              .controller!
              .text,
          'Herat',
        );
      }

      await tester.enterText(field, '  Airport, Gate 2  ');
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.text('Tap the map to place a pin.'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.byType(FlutterMap));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byType(MarkerLayer), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(pickup(), '  Airport, Gate 2  ');
      await book();
      expect(pickup(), 'Airport, Gate 2');

      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(choose);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FlutterMap));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this location'));
      await tester.pumpAndSettle();
      const pin = '34.352900, 62.204000';
      expect(pickup(), pin);
      await book();
      expect(pickup(), pin);
      await tester.tap(find.byTooltip('Choose on map'));
      await tester.pumpAndSettle();
      expect(find.text(pin), findsOneWidget);
      expect(
        tester
            .widget<MarkerLayer>(find.byType(MarkerLayer))
            .markers
            .single
            .point,
        cities['Herat'],
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'New address');
      expect(pickup(), 'New address');

      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear pickup location'));
      await tester.pumpAndSettle();
      await book();
      expect(pickup(), 'Herat');
      router.go('/');
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Delivery pin updates quote and online methods show instructions and Visa charge',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final api = TestApi(await SharedPreferences.getInstance())
        ..checkoutOptions = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiProvider.overrideWithValue(api),
            pickupTilesProvider.overrideWith((_) => TestTiles()),
            officeTilesProvider.overrideWith((_) => TestTiles()),
          ],
          child: const NojoomRent(),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/reserve/1');
      await tester.pumpAndSettle();
      expect(
        find.text('Herat Afghanistan, Mojtma Noewardat Afghanistan'),
        findsOneWidget,
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Optional services'));
      expect(find.textContaining('20 AFN ≈ USD 0.30'), findsOneWidget);
      await tap(find.widgetWithText(SwitchListTile, 'Delivery'));
      await tester.tapAt(
        tester.getCenter(find.byType(FlutterMap)) + const Offset(45, 0),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tap(find.text('Use this location'));
      expect(api.lastQuote!['delivery_lng'], greaterThan(62.204));
      expect(api.selected, ['delivery']);
      expect(find.textContaining('1.5 km'), findsOneWidget);
      final preferences = ProviderScope.containerOf(
        tester.element(find.byType(Pick<int>)),
      ).read(preferencesProvider.notifier);
      preferences.set('currency', 'USD');
      await tester.pumpAndSettle();
      expect(find.text(r'$0.45'), findsOneWidget);
      preferences.set('currency', 'EUR');
      await tester.pumpAndSettle();
      expect(find.text('0.40 EUR'), findsOneWidget);
      await tap(find.byType(Pick<int>));
      await tap(find.textContaining('My bank').last);
      expect(find.text('Account 123'), findsOneWidget);
      await tap(find.byType(Pick<int>));
      await tap(find.text('Card or wallet · HesabPay (AFN)').last);
      expect(
        find.textContaining('Choose a supported card or wallet on HesabPay'),
        findsOneWidget,
      );
      expect(find.text('Account 123'), findsNothing);
      expect(find.text('Continue to payment'), findsOneWidget);
      expect(find.text('Confirm reservation'), findsNothing);
      await tap(find.byType(Pick<int>));
      await tap(find.textContaining('International Visa').last);
      expect(find.text('USD 13.80'), findsOneWidget);
      await tap(find.text('Rental terms and conditions'));
      expect(find.textContaining('22%'), findsOneWidget);
      router.go('/');
      await tester.pumpAndSettle();
    },
  );

  for (final (label, reviews, visible) in [
    ('no', <Json>[], false),
    (
      'one',
      [
        {'name': 'Sara', 'rating': 5, 'body': 'Smooth ride'},
      ],
      true,
    ),
  ]) {
    testWidgets('Reviews section is hidden only when there are none ($label)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final api = TestApi(await SharedPreferences.getInstance())
        ..reviews = reviews;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: const NojoomRent(),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/vehicle/1');
      await tester.pumpAndSettle();
      expect(find.text('Reviews'), visible ? findsOneWidget : findsNothing);
      expect(find.text('No reviews yet'), findsNothing);
      router.go('/');
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
    'Phone catalog, filters, booking quote, profile and RTL switching',
    (tester) async {
      tester.view.physicalSize = const Size(340, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final api = TestApi(await SharedPreferences.getInstance());
      final container = ProviderContainer.test(
        overrides: [apiProvider.overrideWithValue(api)],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const NojoomRent(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hello, Sara'), findsOneWidget);
      expect(find.text('Featured cars'), findsOneWidget);
      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Polo');
      await tester.pumpAndSettle();
      expect(find.text('No vehicles found'), findsOneWidget);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      expect(find.text('Polo'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Availability'), findsOneWidget);
      await tester.tap(find.text('Reset filters'));
      await tester.pumpAndSettle();
      expect(find.text('Filters'), findsNothing);
      await tester.enterText(find.byType(TextField), 'BMW');
      await tester.pumpAndSettle();
      await tester.tap(find.text('BMW M5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Book now'));
      await tester.pumpAndSettle();
      expect(find.text('Reserve car'), findsOneWidget);
      await tester.ensureVisible(find.text('Optional services'));
      await tester.tap(find.text('Optional services'));
      await tester.pumpAndSettle();
      final driver = find.widgetWithText(SwitchListTile, 'Driver');
      await tester.ensureVisible(driver);
      await tester.tap(driver);
      await tester.pumpAndSettle();
      expect(api.selected, ['driver']);
      expect(find.text('Driving license'), findsNothing);
      await tester.tap(driver);
      await tester.pumpAndSettle();
      expect(api.selected, isEmpty);
      await tester.scrollUntilVisible(
        find.text('Driving license'),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.scrollUntilVisible(
        find.text('Confirm reservation'),
        260,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('920 AFN'), findsOneWidget);
      await tester.ensureVisible(find.text('Confirm reservation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm reservation'));
      await tester.pumpAndSettle();
      expect(
        find.text('Upload the required documents.').hitTestable(),
        findsOneWidget,
      );
      router.go('/profile');
      await tester.pumpAndSettle();
      expect(find.text('Preferences'), findsOneWidget);
      for (final locale in ['fa', 'ar']) {
        container.read(preferencesProvider.notifier).set('lang', locale);
        container.read(preferencesProvider.notifier).set('theme', 'dark');
        router.go('/');
        await tester.pumpAndSettle();
        expect(
          Directionality.of(
            tester.element(find.text(locale == 'ar' ? 'الرئيسية' : 'خانه')),
          ),
          TextDirection.rtl,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoTabBar;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/navigation.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/main.dart' show rentalTheme;

const paths = ['/', '/explore', '/bookings', '/favorites', '/profile'];

Future<GoRouter> showTabs(
  WidgetTester tester, {
  int? iosVersion,
  String language = 'en',
  double width = 390,
  double scale = 1,
  double bottomInset = 0,
  bool reduceMotion = false,
  bool? dark,
}) async {
  PlatformInfo.debugIsIOSOverride = iosVersion != null;
  PlatformInfo.debugIOSVersionOverride = iosVersion;
  addTearDown(() {
    PlatformInfo.debugIOSVersionOverride = null;
    PlatformInfo.debugIsIOSOverride = null;
  });
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    routes: [
      ShellRoute(
        builder: (context, state, child) => Navigation(state.uri.path, child),
        routes: [
          for (final path in paths)
            GoRoute(
              path: path,
              builder: (_, state) => Scaffold(
                body: Body([
                  Text(state.uri.toString()),
                  const SizedBox(height: 1300),
                  const Text('End of list'),
                ]),
              ),
            ),
        ],
      ),
      GoRoute(path: '/login', builder: (_, _) => const Text('Login')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      routerConfig: router,
      theme: rentalTheme(dark ?? (language != 'en'), language),
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('ar')],
      locale: Locale(language),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduceMotion,
          padding: EdgeInsets.only(bottom: bottomInset),
        ),
        child: child!,
      ),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  // On a desktop test host the package uses Cupertino buttons in place of
  // UIKit. Shape RTL labels with the app font instead of square test glyphs.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = FontLoader('CupertinoSystemText')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn.ttf'));
    await font.load();
    for (final family in ['Manrope', 'Vazirmatn']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
  });

  testWidgets(
    'Android bar follows routes and keeps content above the gesture area',
    (tester) async {
      final router = await showTabs(tester, bottomInset: 24);
      final bar = find.byType(NavigationBar);
      NavigationBar current() => tester.widget<NavigationBar>(bar);
      expect(find.byType(CupertinoTabBar), findsNothing);
      expect(find.byType(IOS26NativeTabBar), findsNothing);
      expect(tester.getBottomLeft(bar).dy, lessThanOrEqualTo(844 - 24));
      const labels = ['Home', 'Explore', 'Bookings', 'Favorites', 'Profile'];
      for (final i in [1, 2, 3, 4, 0]) {
        await tester.tap(find.text(labels[i]));
        await tester.pumpAndSettle();
        expect(current().selectedIndex, i);
        expect(find.text(paths[i]), findsOneWidget);
      }
      router.go('/explore?brand=BMW');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      expect(find.text('/explore?brand=BMW'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('End of list')).dy,
        lessThan(tester.getTopLeft(bar).dy),
      );
    },
  );

  for (final language in ['en', 'fa', 'ar']) {
    testWidgets('Android tabs fit a narrow screen in $language', (
      tester,
    ) async {
      await showTabs(tester, language: language, width: 320, scale: 1.6);
      final bar = find.byType(NavigationBar);
      final tabs = find.byType(NavigationDestination);
      expect(tabs, findsNWidgets(5));
      final highlight = find.byKey(const ValueKey('android-tab-highlight'));
      final first = tester.getCenter(tabs.first).dx;
      final last = tester.getCenter(tabs.last).dx;
      expect(first < last, language == 'en');
      expect(tester.getCenter(highlight).dx, closeTo(first, .5));
      final labels = find.descendant(of: bar, matching: find.byType(Text));
      expect(labels, findsNWidgets(5));
      final baseline = tester.getCenter(labels.first).dy;
      for (var i = 1; i < 5; i++) {
        expect(tester.getCenter(labels.at(i)).dy, closeTo(baseline, 1));
      }
      for (final tab in tabs.evaluate()) {
        final size = tab.size!;
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      await tester.tap(tabs.last);
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(bar).selectedIndex, 4);
      expect(tester.getCenter(highlight).dx, closeTo(last, .5));
    });
  }

  testWidgets('Android selection settles on the last of several quick taps', (
    tester,
  ) async {
    await showTabs(tester, dark: true);
    for (final label in ['Explore', 'Favorites', 'Bookings']) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
    }
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey('android-tab-highlight'));
    expect(
      tester.getCenter(selected).dx,
      closeTo(tester.getCenter(find.text('Bookings')).dx, .5),
    );
    expect(find.text('/bookings'), findsOneWidget);
  });

  testWidgets('Android reduced motion moves the lifted icon immediately', (
    tester,
  ) async {
    await showTabs(tester, reduceMotion: true);
    final selected = find.byKey(const ValueKey('android-tab-highlight'));
    final initialHeight = tester.getSize(selected).height;
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump();
    expect(
      tester.getCenter(selected).dx,
      closeTo(tester.getCenter(find.text('Profile')).dx, .5),
    );
    expect(tester.getRect(selected).height, closeTo(initialHeight, .5));
  });

  testWidgets('Android dock stays centered on a tablet', (tester) async {
    await showTabs(tester, width: 1024);
    final bar = find.byType(NavigationBar);
    expect(tester.getSize(bar).width, lessThanOrEqualTo(560));
    expect(tester.getCenter(bar).dx, closeTo(512, .5));
    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    final highlight = find.byKey(const ValueKey('android-tab-highlight'));
    expect(tester.getCenter(highlight).dx, closeTo(512, .5));
  });

  testWidgets(
    'iOS 26 native tabs follow routes, deep links and screens above the shell',
    (tester) async {
      final router = await showTabs(tester, iosVersion: 26);
      final bar = find.byType(IOS26NativeTabBar);
      IOS26NativeTabBar current() => tester.widget<IOS26NativeTabBar>(bar);
      expect(current().destinations.map((tab) => tab.label), [
        'Home',
        'Explore',
        'My Bookings',
        'Favorites',
        'Profile',
      ]);
      expect(current().destinations.map((tab) => tab.icon), [
        'house',
        'safari',
        'calendar',
        'heart',
        'person.crop.circle',
      ]);
      for (final i in [1, 2, 3, 4, 0]) {
        current().onTap(i);
        await tester.pumpAndSettle();
        expect(current().selectedIndex, i);
        expect(find.text(paths[i]), findsOneWidget);
      }
      router.go('/explore?brand=BMW');
      await tester.pumpAndSettle();
      expect(current().selectedIndex, 1);
      current().onTap(1);
      await tester.pumpAndSettle();
      expect(find.text('/explore?brand=BMW'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('End of list')).dy,
        lessThan(tester.getTopLeft(bar).dy),
      );
      router.push('/login');
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(current().selectedIndex, 1);
    },
  );

  for (final lang in ['ar', 'fa']) {
    testWidgets(
      'iOS native tab bar follows in-app dark mode and $lang direction',
      (tester) async {
        await showTabs(tester, iosVersion: 27, language: lang);
        final bar = find.byType(IOS26NativeTabBar);
        final context = tester.element(bar);
        expect(Directionality.of(context), TextDirection.rtl);
        expect(MediaQuery.platformBrightnessOf(context), Brightness.dark);
        final native = tester.widget<IOS26NativeTabBar>(bar);
        expect(
          native.destinations.first.label,
          lang == 'fa' ? 'خانه' : 'الرئيسية',
        );
        expect(native.tint, Theme.of(context).colorScheme.primary);
      },
    );
  }

  testWidgets('older iOS uses the five Cupertino tabs', (tester) async {
    await showTabs(tester, iosVersion: 18);
    expect(find.byType(IOS26NativeTabBar), findsNothing);
    final bar = find.byType(CupertinoTabBar);
    expect(tester.widget<CupertinoTabBar>(bar).items, hasLength(5));
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoTabBar>(bar).currentIndex, 3);
    expect(find.text('/favorites'), findsOneWidget);
  });
}

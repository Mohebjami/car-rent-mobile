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
  required int iosVersion,
  String language = 'en',
}) async {
  PlatformInfo.debugIsIOSOverride = true;
  PlatformInfo.debugIOSVersionOverride = iosVersion;
  addTearDown(() {
    PlatformInfo.debugIOSVersionOverride = null;
    PlatformInfo.debugIsIOSOverride = null;
  });
  tester.view.physicalSize = const Size(390, 844);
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
      theme: rentalTheme(language != 'en', language),
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('ar')],
      locale: Locale(language),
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

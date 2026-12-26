import 'dart:async';

import 'package:country_picker/country_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/navigation.dart';
import 'core/ui.dart';
import 'features/account/alert_monitor.dart';
import 'features/account/auth.dart';
import 'features/account/profile.dart';
import 'features/account/notifications.dart';
import 'features/booking/checkout.dart';
import 'features/booking/trips.dart';
import 'features/booking/ledger.dart';
import 'features/fleet/details.dart';
import 'features/fleet/explore.dart';
import 'features/fleet/home.dart';
import 'features/owner/dashboard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [apiProvider.overrideWithValue(RentalApi(null))],
      child: const NojoomRent(),
    ),
  );
}

int _id(GoRouterState s) => int.tryParse(s.pathParameters['id'] ?? '') ?? 0;
final router = GoRouter(
  routes: [
    ShellRoute(
      builder: (c, s, w) => Navigation(s.uri.path, w),
      routes: [
        for (final item in <String, Widget Function(GoRouterState)>{
          '/': (_) => const Home(),
          '/explore': (s) =>
              Explore(s.uri.queryParameters, key: ValueKey(s.uri.toString())),
          '/bookings': (_) => const Trips(),
          '/favorites': (_) => const Favorites(),
          '/profile': (_) => const Profile(),
        }.entries)
          GoRoute(
            path: item.key,
            pageBuilder: (c, s) => CustomTransitionPage(
              key: s.pageKey,
              child: item.value(s),
              transitionDuration: const Duration(milliseconds: 180),
              transitionsBuilder: (c, a, b, w) =>
                  FadeTransition(opacity: a, child: w),
            ),
          ),
      ],
    ),
    GoRoute(path: '/vehicle/:id', builder: (c, s) => Details(_id(s))),
    GoRoute(
      path: '/reserve/:id',
      builder: (c, s) => Checkout(_id(s), initialPickup: s.extra as String?),
    ),
    GoRoute(
      path: '/booking/:id',
      builder: (c, s) => TripDetails(
        _id(s),
        s.uri.queryParameters.containsKey('new'),
        openPayment: s.extra == true,
        key: ValueKey(_id(s)),
      ),
    ),
    GoRoute(
      path: '/messages/:id',
      builder: (c, s) => Inbox('bookings/${_id(s)}/messages'),
    ),
    GoRoute(
      path: '/inquiries/:id/:customer',
      builder: (c, s) {
        final customer = int.tryParse(s.pathParameters['customer'] ?? '') ?? 0;
        return Inbox('inquiries/${_id(s)}/$customer/messages');
      },
    ),
    GoRoute(path: '/listing', builder: (c, s) => Listing(s.extra as Json?)),
    for (final item in const <String, Widget>{
      '/login': Login(),
      '/payments': Ledger(),
      '/owner-payments': Ledger(owner: true),
      '/edit': EditAccount(false),
      '/business': EditAccount(true),
      '/owner': Dashboard(),
      '/support': Inbox('tickets'),
      '/alerts': NotificationsPage(),
      '/inquiries': Inquiries(),
    }.entries)
      GoRoute(path: item.key, builder: (c, s) => item.value),
  ],
);
ThemeData rentalTheme(bool dark, String lang) {
  final background = dark
      ? AppColors.darkBackground
      : AppColors.backgroundColor;
  final color = dark
      ? Color.lerp(AppColors.mainColor, AppColors.darkText, .46)!
      : AppColors.mainColor;
  final ink = dark ? AppColors.darkText : AppColors.textColor;
  final panel = dark ? AppColors.darkPanel : AppColors.panelColor;
  final muted = dark ? AppColors.darkMuted : AppColors.mutedColor;
  final line = dark ? AppColors.darkLine : AppColors.lineColor;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(15));
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: lang == 'en' ? 'Manrope' : 'Vazirmatn',
    fontFamilyFallback: const ['Vazirmatn', 'Manrope'],
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: AppColors.mainColor,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: color,
          onPrimary: dark ? background : AppColors.onMainColor,
          surface: background,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceContainer: panel,
          outlineVariant: line,
          shadow: AppColors.shadowColor,
          error: dark
              ? Color.lerp(AppColors.errorColor, AppColors.darkText, .45)
              : AppColors.errorColor,
        ),
  );
  TextStyle title(double size) => TextStyle(
    color: ink,
    fontWeight: FontWeight.w800,
    letterSpacing: lang == 'en' ? -.5 : 0,
    fontSize: size,
  );
  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: base.textTheme
        .apply(bodyColor: ink, displayColor: ink)
        .copyWith(
          titleMedium: title(17),
          titleLarge: title(21),
          headlineSmall: title(24),
          headlineMedium: title(30),
        ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.mainColor,
        foregroundColor: AppColors.onMainColor,
        minimumSize: const Size(50, 52),
        shape: shape,
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(40, 48),
        shape: shape,
      ),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: title(21),
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: color, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide.none,
      shape: const StadiumBorder(),
      backgroundColor: panel,
      selectedColor: AppColors.mainColor,
      labelStyle: TextStyle(color: ink, fontWeight: FontWeight.w700),
      secondaryLabelStyle: const TextStyle(
        color: AppColors.onMainColor,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

final _pushAccount = Provider<int?>((ref) {
  if (ref.watch(firebaseReadyProvider).value != true ||
      ref.watch(catalogProvider).value?['firebase'] != true) {
    return null;
  }
  return ref.watch(accountProvider).value?['id'] as int?;
});

class NojoomRent extends ConsumerStatefulWidget {
  const NojoomRent({super.key});
  @override
  ConsumerState<NojoomRent> createState() => _NojoomRentState();
}

class _NojoomRentState extends ConsumerState<NojoomRent> {
  StreamSubscription? messages, tokens, opened;
  @override
  void initState() {
    super.initState();
    ref.listenManual(_pushAccount, (_, id) {
      if (id != null) {
        unawaited(
          registerNotifications(ref.api).catchError((Object error) {
            debugPrint('Push registration unavailable: ${error.runtimeType}');
          }),
        );
      }
    }, fireImmediately: true);
    ref.listenManual(firebaseReadyProvider, (_, next) {
      if (next.value == true && messages == null) _listenForMessages();
    }, fireImmediately: true);
  }

  void _listenForMessages() {
    messages = FirebaseMessaging.onMessage.listen((event) {
      if (!mounted || ref.user == null) return;
      ref.invalidate(resourceProvider('alerts'));
      ref.invalidate(resourceProvider('inquiries'));
      ref.invalidate(resourceProvider('bookings'));
    });
    opened = FirebaseMessaging.onMessageOpenedApp.listen((_) => _openAlerts());
    unawaited(_openInitialMessage());
    tokens = FirebaseMessaging.instance.onTokenRefresh.listen((value) async {
      if (mounted && ref.user != null && ref.api.device != null) {
        try {
          await ref.api.rememberDevice(value);
        } catch (_) {
          debugPrint('Could not refresh notification registration.');
        }
      }
    });
  }

  void _openAlerts() {
    if (!mounted) return;
    ref.invalidate(resourceProvider('alerts'));
    if (router.state.uri.path != '/alerts') router.push('/alerts');
  }

  Future<void> _openInitialMessage() async {
    try {
      final msg = await FirebaseMessaging.instance.getInitialMessage();
      if (msg != null) _openAlerts();
    } catch (_) {
      debugPrint('Could not read the initial notification.');
    }
  }

  @override
  void dispose() {
    opened?.cancel();
    messages?.cancel();
    tokens?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final lang = prefs['lang'] ?? 'en';
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: appName,
      routerConfig: router,
      builder: (_, child) => AlertMonitor(router: router, child: child!),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          ...const MaterialScrollBehavior().dragDevices,
          PointerDeviceKind.mouse,
        },
      ),
      theme: rentalTheme(false, lang),
      darkTheme: rentalTheme(true, lang),
      themeMode: ThemeMode.values.firstWhere(
        (v) => v.name == prefs['theme'],
        orElse: () => ThemeMode.system,
      ),
      locale: Locale(lang),
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('ar')],
      localizationsDelegates: const [
        ...GlobalMaterialLocalizations.delegates,
        CountryLocalizations.delegate,
      ],
    );
  }
}

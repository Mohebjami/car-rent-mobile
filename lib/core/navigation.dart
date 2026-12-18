import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoTabBar;
import 'package:flutter/foundation.dart' show kIsWeb;

import 'ui.dart';

const _tabs = [
  (
    path: '/',
    label: 'Home',
    material: (Icons.home_outlined, Icons.home_rounded),
    cupertino: (CupertinoIcons.house, CupertinoIcons.house_fill),
    symbols: ('house', 'house.fill'),
  ),
  (
    path: '/explore',
    label: 'Explore',
    material: (Icons.explore_outlined, Icons.explore_rounded),
    cupertino: (CupertinoIcons.compass, CupertinoIcons.compass_fill),
    symbols: ('safari', 'safari.fill'),
  ),
  (
    path: '/bookings',
    label: 'My Bookings',
    material: (Icons.calendar_month_outlined, Icons.calendar_month_rounded),
    cupertino: (CupertinoIcons.calendar, CupertinoIcons.calendar),
    symbols: ('calendar', 'calendar'),
  ),
  (
    path: '/favorites',
    label: 'Favorites',
    material: (Icons.favorite_outline, Icons.favorite),
    cupertino: (CupertinoIcons.heart, CupertinoIcons.heart_fill),
    symbols: ('heart', 'heart.fill'),
  ),
  (
    path: '/profile',
    label: 'Profile',
    material: (Icons.person_outline_rounded, Icons.person_rounded),
    cupertino: (
      CupertinoIcons.person_crop_circle,
      CupertinoIcons.person_crop_circle_fill,
    ),
    symbols: ('person.crop.circle', 'person.crop.circle.fill'),
  ),
];

class Navigation extends StatelessWidget {
  final Widget child;
  final String path;
  const Navigation(this.path, this.child, {super.key});

  @override
  Widget build(BuildContext context) {
    final glass = PlatformInfo.isIOS26OrHigher();
    final android =
        !kIsWeb && Theme.of(context).platform == TargetPlatform.android;
    return Scaffold(
      extendBody: glass,
      body: child,
      bottomNavigationBar: PlatformInfo.isIOS
          ? _iosBar(context, glass)
          : android
          ? _androidBar(context)
          : _materialBar(context),
    );
  }

  void _select(BuildContext context, String next) {
    if (path != next) context.go(next);
  }

  Widget _iosBar(BuildContext context, bool glass) {
    final index = _tabs.indexWhere((tab) => tab.path == path);
    final theme = Theme.of(context);
    void select(int i) => _select(context, _tabs[i].path);

    if (glass) {
      // The native bar reads platform brightness. Honor the in-app override.
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(platformBrightness: theme.brightness),
        child: IOS26NativeTabBar(
          selectedIndex: index,
          onTap: select,
          tint: theme.colorScheme.primary,
          minimizeBehavior: TabBarMinimizeBehavior.never,
          destinations: [
            for (final tab in _tabs)
              AdaptiveNavigationDestination(
                label: context.t(tab.label),
                icon: tab.symbols.$1,
                selectedIcon: tab.symbols.$2,
              ),
          ],
        ),
      );
    }

    return CupertinoTabBar(
      currentIndex: index,
      onTap: select,
      activeColor: theme.colorScheme.primary,
      inactiveColor: context.muted,
      backgroundColor: theme.colorScheme.surface,
      items: [
        for (final tab in _tabs)
          BottomNavigationBarItem(
            label: context.t(tab.label),
            icon: Icon(tab.cupertino.$1),
            activeIcon: Icon(tab.cupertino.$2),
          ),
      ],
    );
  }

  Widget _androidBar(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(24);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final width = MediaQuery.sizeOf(context).width;
    String label(String title) => context.t(switch (title) {
      'My Bookings' => 'Bookings',
      'Favorites' when rtl => 'Saved',
      'Profile' when rtl => 'Account',
      _ => title,
    });
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: context.dark ? context.panel : theme.colorScheme.surface,
            borderRadius: radius,
            border: Border.all(color: context.line),
            boxShadow: [
              BoxShadow(
                color: context.dark ? Colors.black38 : const Color(0x15152d68),
                blurRadius: 22,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: (width / 310).clamp(1.0, 1.3),
              child: NavigationBar(
                selectedIndex: _tabs.indexWhere((tab) => tab.path == path),
                onDestinationSelected: (i) => _select(context, _tabs[i].path),
                backgroundColor: Colors.transparent,
                elevation: 0,
                height: 72,
                animationDuration: const Duration(milliseconds: 250),
                indicatorColor: blue,
                indicatorShape: const StadiumBorder(),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return theme.textTheme.labelMedium!.copyWith(
                    color: selected ? theme.colorScheme.primary : context.muted,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 11,
                    letterSpacing: 0,
                  );
                }),
                destinations: [
                  for (final tab in _tabs)
                    NavigationDestination(
                      label: label(tab.label),
                      tooltip: context.t(tab.label),
                      icon: Icon(tab.material.$1, color: context.muted),
                      selectedIcon: Icon(tab.material.$2, color: Colors.white),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _materialBar(BuildContext c) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: c.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            for (final tab in _tabs)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _select(c, tab.path),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 2,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          path == tab.path ? tab.material.$2 : tab.material.$1,
                          color: path == tab.path
                              ? Theme.of(c).colorScheme.primary
                              : c.muted,
                          size: 25,
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          child: Text(
                            c.t(tab.label),
                            style: TextStyle(
                              color: path == tab.path
                                  ? Theme.of(c).colorScheme.primary
                                  : c.muted,
                              fontWeight: path == tab.path
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

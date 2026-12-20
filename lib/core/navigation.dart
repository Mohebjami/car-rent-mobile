import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoTabBar;
import 'package:flutter/foundation.dart' show kIsWeb;

import 'dock_icon.dart';
import 'ui.dart';

const _tabs = [
  (
    path: '/',
    label: 'Home',
    android: DockGlyph.home,
    material: (Icons.home_outlined, Icons.home_rounded),
    cupertino: (CupertinoIcons.house, CupertinoIcons.house_fill),
    symbols: ('house', 'house.fill'),
  ),
  (
    path: '/explore',
    label: 'Explore',
    android: DockGlyph.compass,
    material: (Icons.explore_outlined, Icons.explore_rounded),
    cupertino: (CupertinoIcons.compass, CupertinoIcons.compass_fill),
    symbols: ('safari', 'safari.fill'),
  ),
  (
    path: '/bookings',
    label: 'My Bookings',
    android: DockGlyph.calendar,
    material: (Icons.calendar_month_outlined, Icons.calendar_month_rounded),
    cupertino: (CupertinoIcons.calendar, CupertinoIcons.calendar),
    symbols: ('calendar', 'calendar'),
  ),
  (
    path: '/favorites',
    label: 'Favorites',
    android: DockGlyph.heart,
    material: (Icons.favorite_outline, Icons.favorite),
    cupertino: (CupertinoIcons.heart, CupertinoIcons.heart_fill),
    symbols: ('heart', 'heart.fill'),
  ),
  (
    path: '/profile',
    label: 'Profile',
    android: DockGlyph.profile,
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
    final index = _tabs.indexWhere((tab) => tab.path == path);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    String label(String title) => context.t(switch (title) {
      'My Bookings' => 'Bookings',
      'Favorites' when rtl => 'Saved',
      'Profile' when rtl => 'Account',
      _ => title,
    });

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Stack(
              children: [
                Positioned.fill(
                  top: 16,
                  child: TweenAnimationBuilder<List<double>>(
                    tween: _DockDepths(rtl ? _tabs.length - index - 1 : index),
                    curve: Curves.easeOutCubic,
                    duration: duration,
                    builder: (context, depths, _) =>
                        CustomPaint(painter: _DockSurface(context, depths)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final slot = bounds.maxWidth / _tabs.length;
                      return MediaQuery.withClampedTextScaling(
                        maxScaleFactor: (slot / 56).clamp(1, 1.3),
                        child: NavigationBar(
                          selectedIndex: index,
                          onDestinationSelected: (i) =>
                              _select(context, _tabs[i].path),
                          backgroundColor: Colors.transparent,
                          indicatorColor: Colors.transparent,
                          elevation: 0,
                          height: 82,
                          animationDuration: duration,
                          labelPadding: const EdgeInsets.only(top: 10),
                          labelTextStyle: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            final selected = states.contains(
                              WidgetState.selected,
                            );
                            return theme.textTheme.labelMedium!.copyWith(
                              color: selected
                                  ? theme.colorScheme.primary
                                  : context.muted,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              fontSize: slot < 61 ? 10.5 : 11.5,
                              height: 1.35,
                              letterSpacing: rtl ? 0 : -.15,
                            );
                          }),
                          destinations: [
                            for (final (i, tab) in _tabs.indexed)
                              NavigationDestination(
                                label: label(tab.label),
                                tooltip: context.t(tab.label),
                                icon: _DockIcon(
                                  glyph: tab.android,
                                  selected: i == index,
                                  duration: duration,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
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

// Each destination has its own depth so the two cutouts open and close
// in place, even when a second tap interrupts a transition.
class _DockDepths extends Tween<List<double>> {
  _DockDepths(int selected) : super(end: _targets[selected]);

  static final _targets = List.generate(
    _tabs.length,
    (selected) =>
        List<double>.generate(_tabs.length, (i) => i == selected ? 1 : 0),
  );

  @override
  List<double> lerp(double t) =>
      List.generate(end!.length, (i) => begin![i] + (end![i] - begin![i]) * t);
}

class _DockSurface extends CustomPainter {
  _DockSurface(BuildContext context, this.depths)
    : fill = context.dark
          ? context.panel
          : Theme.of(context).colorScheme.surface,
      line = context.line,
      shadow = AppColors.shadowColor.withValues(
        alpha: context.dark ? .32 : .11,
      );

  final List<double> depths;
  final Color fill, line, shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const r = 23.0;
    // The 6 dp horizontal inset matches the row of touch targets.
    final slot = (w - 12) / depths.length;
    final outline = Path()..moveTo(0, r);
    for (final (i, depth) in depths.indexed) {
      final x = 6 + (i + .5) * slot;
      final y = 18 * depth;
      final start = i == 0;
      final end = i == depths.length - 1;
      if (start) {
        outline.cubicTo(0, 10 - 12 * depth, 10, 0, r + (x - 25 - r) * depth, y);
      } else {
        outline.lineTo(x - slot / 2, 0);
        outline.cubicTo(x - 27, 0, x - 28, 8 * depth, x - 25, y);
      }
      outline.cubicTo(
        x - 16,
        42 * depth,
        x + 16,
        42 * depth,
        end ? w - r + (x + 25 - w + r) * depth : x + 25,
        y,
      );
      if (end) {
        outline.cubicTo(w - 10, 0, w, 10 - 12 * depth, w, r);
      } else {
        outline.cubicTo(x + 28, 8 * depth, x + 27, 0, x + slot / 2, 0);
      }
    }
    outline
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
    canvas.drawPath(
      outline.shift(const Offset(0, 4)),
      BoxShadow(color: shadow, blurRadius: 18).toPaint(),
    );
    canvas.drawPath(outline, Paint()..color = fill);
    canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .75
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(_DockSurface old) =>
      old.depths != depths ||
      old.line != line ||
      old.fill != fill ||
      old.shadow != shadow;
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({
    required this.glyph,
    required this.selected,
    required this.duration,
  });

  final DockGlyph glyph;
  final bool selected;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    const main = AppColors.mainColor;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, lift, child) => Transform.translate(
        offset: Offset(0, 9 - 12 * lift),
        child: SizedBox(
          width: 52,
          height: 32,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (lift > 0)
                Positioned(
                  top: -6,
                  width: 44,
                  height: 44,
                  child: Transform.scale(
                    key: selected
                        ? const ValueKey('android-tab-highlight')
                        : null,
                    scale: lift,
                    child: child,
                  ),
                ),
              CustomPaint(
                size: Size.square(23 + lift * 2),
                painter: DockIconPainter(
                  glyph,
                  Color.lerp(context.muted, AppColors.onMainColor, lift)!,
                ),
              ),
            ],
          ),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(main, AppColors.onMainColor, .2)!,
              main,
              Color.lerp(main, AppColors.black, .16)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: main.withValues(alpha: .27),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      ),
    );
  }
}

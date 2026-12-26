import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/ui.dart';
import '../account/alert_monitor.dart';
import 'components.dart';
import 'domain.dart';
import 'locations.dart';

class Home extends ConsumerWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final city = ref.watch(preferencesProvider)['city'] ?? 'Herat';
    final user = ref.watch(accountProvider).value;
    final unread = ref.watch(unreadAlertsProvider);
    final range = ref.watch(periodProvider);
    return SafeArea(
      bottom: false,
      child: Remote('catalog', (data) {
        final fleet = records(data['vehicles']);
        final brands = fleet.map((v) => v['brand'] as String).toSet();
        final promotions = records(data['promotions']);
        final offers = [
          for (final ad in records(data['ads']))
            {
              ...ad,
              'promotion': promotions
                  .where(
                    (p) => p['code'] == ad['code']?.toString().toUpperCase(),
                  )
                  .firstOrNull,
            },
          ...promotions,
        ];
        final featured = availableFirst(
          fleet.where((v) => v['featured'] == true),
          range,
          city: city,
        );
        final available = fleet.where((v) => v.availableFor(range)).toList();
        final categoryIds = available.map((v) => v['category_id']).toSet();
        final categories = records(data['categories'])
            .where((category) => categoryIds.contains(category['id']))
            .toList();
        final local = available.where((v) => v['location'] == city).toList();
        final recommendations = local.isEmpty
            ? availableFirst(fleet, range)
            : local;
        void explore([Map<String, String> query = const {}]) => c.go(
          Uri(
            path: '/explore',
            queryParameters: query.isEmpty ? {'all': '1'} : query,
          ).toString(),
        );
        return Body(
          [
            Row(
              children: [
                ClipOval(
                  child: Image.asset(
                    appLogo,
                    width: 46,
                    height: 46,
                    semanticLabel: appName,
                  ),
                ),
                side,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user == null
                            ? c.t('Welcome to $appName')
                            : "${c.t('Hello')}, ${user['name'].split(' ').first}",
                        style: TextStyle(
                          color: c.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        maxLines: user == null ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      InkWell(
                        onTap: () => showModalBottomSheet(
                          context: c,
                          useRootNavigator: true,
                          showDragHandle: true,
                          builder: (ctx) => SafeArea(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ListTile(
                                    leading: const Icon(
                                      Icons.my_location,
                                      color: AppColors.mainColor,
                                    ),
                                    title: Text(c.t('Use nearest pickup city')),
                                    onTap: () => guard(ctx, () async {
                                      final nearest = await nearestCity();
                                      if (ctx.mounted) {
                                        ref
                                            .read(preferencesProvider.notifier)
                                            .set('city', nearest);
                                        Navigator.pop(ctx);
                                      }
                                    }),
                                  ),
                                  for (final place in {
                                    ...cities.keys,
                                    ...fleet.map(
                                      (v) => v['location'] as String,
                                    ),
                                  })
                                    ListTile(
                                      leading: const Icon(
                                        Icons.location_on_outlined,
                                      ),
                                      title: Text(c.t(place)),
                                      trailing: place == city
                                          ? const Icon(
                                              Icons.check_circle,
                                              color: AppColors.mainColor,
                                            )
                                          : null,
                                      onTap: () {
                                        ref
                                            .read(preferencesProvider.notifier)
                                            .set('city', place);
                                        Navigator.pop(ctx);
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                size: 20,
                                color: AppColors.mainColor,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  c.t(city),
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(c).textTheme.titleMedium,
                                ),
                              ),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  style: IconButton.styleFrom(
                    side: BorderSide(color: c.line),
                    minimumSize: const Size.square(46),
                  ),
                  tooltip: c.t('Notifications'),
                  onPressed: () async {
                    if (await requireUser(c, ref) && c.mounted) {
                      c.push('/alerts');
                    }
                  },
                  icon: Badge.count(
                    count: unread,
                    isLabelVisible: unread > 0,
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      size: 25,
                    ),
                  ),
                ),
              ],
            ),
            small,
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => explore({'search': '1'}),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: c.panel,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, color: c.muted),
                          side,
                          Expanded(
                            child: Text(
                              c.t('Search by brand or model'),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                side,
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.mainColor,
                    foregroundColor: AppColors.onMainColor,
                    fixedSize: const Size.square(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  tooltip: c.t('Filters'),
                  onPressed: () => explore({'filters': '1'}),
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
            if (offers.isNotEmpty) ...[gap, Offers(offers)],
            if (brands.isNotEmpty) ...[
              Heading(
                'Popular brands',
                more: () async {
                  final choice = await showModalBottomSheet<String>(
                    context: c,
                    useRootNavigator: true,
                    useSafeArea: true,
                    showDragHandle: true,
                    builder: (context) => SafeArea(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final name in brands.toList()..sort())
                            ListTile(
                              title: Text(name),
                              leading: SizedBox(
                                width: 48,
                                child: BrandLogo(name),
                              ),
                              onTap: () => Navigator.pop(context, name),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (choice != null && c.mounted) explore({'brand': choice});
                },
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final brand in brands)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 14),
                        child: InkWell(
                          onTap: () => explore({'brand': brand}),
                          child: Column(
                            children: [
                              BrandLogo(brand),
                              small,
                              Text(
                                brand,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (featured.isNotEmpty) ...[
              Heading('Featured cars', more: () => explore({'featured': '1'})),
              LayoutBuilder(
                builder: (ctx, b) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final v in featured)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 14),
                          child: SizedBox(
                            width: (b.maxWidth * .88).clamp(230, 380),
                            child: CarCard(v),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (categories.isNotEmpty) ...[
              const Heading('Categories'),
              Wrap(
                spacing: 8,
                children: [
                  for (final category in categories)
                    ActionChip(
                      label: Text(c.t(category['name'])),
                      onPressed: () => explore({
                        'category': category['id'].toString(),
                        'available': '1',
                      }),
                    ),
                ],
              ),
            ],
            Heading(
              'Recommended for you',
              more: local.isEmpty
                  ? () => explore()
                  : () => explore({'location': city, 'available': '1'}),
            ),
            FleetGrid(recommendations.take(6).toList()),
          ],
          refresh: () async {
            final _ = await ref.refresh(catalogProvider.future);
          },
        );
      }),
    );
  }
}

class BrandLogo extends StatelessWidget {
  final String brand;
  const BrandLogo(this.brand, {super.key});

  // Keep the catalog value intact for display and filtering.
  String get _logoName {
    final name = brand
        .trim()
        .toLowerCase()
        .replaceAll('š', 's')
        .replaceAll('ë', 'e')
        .replaceAll('&', ' and ')
        .replaceAll('.', '')
        .replaceAll(RegExp('[^a-z0-9]+'), '-');
    return switch (name) {
      'luxes' || 'lexes' => 'lexus',
      'bnz' ||
      'benz' ||
      'mercedes' ||
      'mercedesbenz' ||
      'mb' => 'mercedes-benz',
      'amg' || 'mercedesamg' => 'mercedes-amg',
      'vw' || 'volks-wagen' => 'volkswagen',
      'chevy' => 'chevrolet',
      'gm' => 'general-motors',
      'landrover' || 'range-rover' || 'rangerover' => 'land-rover',
      'rollsroyce' => 'rolls-royce',
      'astonmartin' => 'aston-martin',
      'alfaromeo' => 'alfa-romeo',
      'gwm' || 'great-wall-motors' => 'great-wall',
      'baic' => 'baic-motor',
      'gac' => 'gac-group',
      'saic' => 'saic-motor',
      'kia-motors' => 'kia',
      'mitsubishi-motors' => 'mitsubishi',
      _ => name,
    };
  }

  // Frame the emblem when there is extra whitespace or a separate wordmark.
  // Each crop is centered horizontally in a 256 px tall PNG (width, height, top).
  static const _emblems = <String, (double, double, double)>{
    'acura': (154, 120, 40),
    'buick': (220, 190, 3),
    'cadillac': (280, 120, 44),
    'chery': (390, 150, 16),
    'chevrolet': (455, 156, 19),
    'geely': (350, 140, 20),
    'honda': (244, 190, 0),
    'hyundai': (314, 174, 3),
    'infiniti': (162, 120, 36),
    'jaguar': (360, 128, 42),
    'land-rover': (320, 176, 40),
    'lexus': (154, 120, 37),
    'mazda': (236, 198, 0),
    'mercedes-benz': (180, 180, 0),
    'mitsubishi': (205, 176, 0),
    'porsche': (190, 174, 12),
    'renault': (160, 186, 0),
    'subaru': (310, 174, 5),
    'suzuki': (160, 138, 15),
    'tesla': (190, 190, 0),
  };

  @override
  Widget build(BuildContext c) {
    final name = _logoName;
    const slot = Size(44, 34);
    var size = slot;
    var alignment = Alignment.center;
    double? scale;
    if (_emblems[name] case (final width, final height, final top)) {
      size = applyBoxFit(BoxFit.contain, Size(width, height), slot).destination;
      scale = width / size.width;
      alignment = Alignment(0, 2 * top / (256 - height) - 1);
    }
    return Container(
      width: 64,
      height: 54,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        color: c.dark ? AppColors.lineColor : c.panel,
      ),
      child: Image.asset(
        'assets/brands/$name.png',
        width: size.width,
        height: size.height,
        scale: scale,
        fit: scale == null ? BoxFit.contain : BoxFit.none,
        alignment: alignment,
        errorBuilder: (c, e, s) =>
            const Icon(Icons.directions_car, color: AppColors.black),
      ),
    );
  }
}

class Offers extends ConsumerStatefulWidget {
  final List<Json> offers;
  const Offers(this.offers, {super.key});
  @override
  ConsumerState<Offers> createState() => _OffersState();
}

class _OffersState extends ConsumerState<Offers> {
  final pager = PageController(keepPage: false);
  int page = 0;
  @override
  void didUpdateWidget(Offers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (page >= widget.offers.length) {
      page = 0;
      if (pager.hasClients) pager.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Column(
    children: [
      SizedBox(
        height:
            (MediaQuery.sizeOf(c).width * .32).clamp(162.0, 265.0) +
            (MediaQuery.textScalerOf(c).scale(48) - 48).clamp(0, 100) * 1.7,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: PageView.builder(
            controller: pager,
            itemCount: widget.offers.length,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (context, index) {
              final offer = widget.offers[index];
              if (offer['image'] != null) return AdBanner(offer);
              return Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: AppColors.overlayColor),
                  Picture(
                    index.isEven
                        ? '/fleet/1492144534655-ae79c964c9d7.jpg'
                        : '/fleet/1503376780353-7e6692767b70.jpg',
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [
                          AppColors.overlayColor.withAlpha(245),
                          AppColors.overlayColor.withAlpha(154),
                          AppColors.overlayColor.withAlpha(18),
                        ],
                        stops: [0, .45, 1],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          c.t(offer['title']).toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color.lerp(
                              AppColors.onOverlayColor,
                              AppColors.mainColor,
                              .2,
                            ),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            fontSize: 10,
                          ),
                        ),
                        FittedBox(
                          child: Text(
                            "${offer['percent']}% ${c.t('off')}",
                            style: const TextStyle(
                              color: AppColors.onOverlayColor,
                              fontWeight: FontWeight.w900,
                              fontSize: 34,
                              letterSpacing: -.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            ref
                                .read(preferencesProvider.notifier)
                                .set('code', offer['code']);
                            toast(c, 'Discount added at checkout');
                            c.go('/explore?available=1');
                          },
                          child: Text(
                            "${c.t('Use')} ${offer['code']}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      if (widget.offers.length > 1) ...[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.offers.length; i++)
                InkWell(
                  onTap: () => pager.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                  ),
                  child: Semantics(
                    button: true,
                    selected: i == page,
                    label: '${i + 1} / ${widget.offers.length}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 7,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: page == i ? 18 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: page == i
                              ? Theme.of(c).colorScheme.primary
                              : c.line,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

class AdBanner extends ConsumerWidget {
  final Json ad;
  const AdBanner(this.ad, {super.key});

  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final String title = ad['title'] ?? '';
    final String subtitle = ad['subtitle'] ?? '';
    final String code = ad['code'] ?? '';
    final String? link = ad['link'];
    final promotion = ad['promotion'] as Json?;
    final hasText = title.isNotEmpty || subtitle.isNotEmpty || code.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        Picture(ad['image']),
        if (hasText)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  AppColors.overlayColor.withAlpha(223),
                  AppColors.overlayColor.withAlpha(96),
                ],
              ),
            ),
          ),
        if (link != null &&
            ['http', 'https'].contains(Uri.tryParse(link)?.scheme))
          Semantics(
            button: true,
            label: title.isEmpty ? c.t('Open ad') : title,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => guard(c, () => openUrl(link)),
            ),
          ),
        if (hasText)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (title.isNotEmpty)
                  Flexible(
                    child: IgnorePointer(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.onOverlayColor,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                if (subtitle.isNotEmpty)
                  Flexible(
                    flex: 2,
                    child: IgnorePointer(
                      child: Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.onOverlayColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                if (code.isNotEmpty) ...[
                  small,
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      if (promotion != null) {
                        ref
                            .read(preferencesProvider.notifier)
                            .set('code', promotion['code']);
                        toast(c, 'Discount added at checkout');
                        c.go('/explore?available=1');
                      } else {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (c.mounted) toast(c, 'Code copied');
                      }
                    },
                    child: Text(
                      promotion == null ? code : "${c.t('Use')} $code",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

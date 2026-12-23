import '../../core/ui.dart';
import 'components.dart';
import 'domain.dart';
import 'pickup.dart';

class Details extends ConsumerStatefulWidget {
  final int id;
  const Details(this.id, {super.key});
  @override
  ConsumerState<Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<Details> {
  int image = 0;
  final gallery = PageController();
  final pickup = TextEditingController();
  @override
  void dispose() {
    gallery.dispose();
    pickup.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final period = ref.watch(periodProvider);
    final account = ref.watch(accountProvider).value;
    return Scaffold(
      body: Remote('catalog', (data) {
        final car = records(data['vehicles'])
            .where((v) => v['id'] == widget.id)
            .firstOrNull;
        if (car == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: TextButton(
                onPressed: () => c.go('/explore?available=1'),
                child: Text(c.t('Browse available cars')),
              ),
            ),
          );
        }
        final photos = car['images'] as List;
        final available = car.availableFor(period);
        final owned = account != null && account['id'] == car['owner_id'];
        final alternative = available ? null : car.nextOpenPeriod(period);
        final category = records(data['categories'])
            .where((v) => v['id'] == car['category_id'])
            .firstOrNull?['name'];
        Future<void> proceed() async {
          if (owned) {
            await c.push('/listing', extra: car);
          } else if (!available) {
            if (alternative == null) {
              c.go('/explore?available=1');
              return;
            }
            final dates =
                "${date(c, alternative.start, year: true)} – ${date(c, alternative.end, year: true)}";
            if (await confirm(c, 'Use next available dates?', dates) &&
                mounted) {
              ref.read(periodProvider.notifier).select(alternative);
            }
          } else if (await requireUser(c, ref) && c.mounted) {
            if (ref.user?['id'] == car['owner_id']) {
              await c.push('/listing', extra: car);
            } else {
              await c.push('/reserve/${widget.id}', extra: pickup.text);
            }
          }
        }

        return Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () => c.canPop() ? c.pop() : c.go('/explore'),
            ),
            title: Text(c.t('Vehicle details')),
            actions: [Heart(widget.id), side],
          ),
          body: Body([
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: AspectRatio(
                aspectRatio: MediaQuery.sizeOf(c).width > 700
                    ? 2.1
                    : carGalleryRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView(
                      controller: gallery,
                      onPageChanged: (i) => setState(() => image = i),
                      children: [
                        for (final photo in photos)
                          GestureDetector(
                            onTap: () => showDialog<void>(
                              context: c,
                              builder: (ctx) => Dialog.fullscreen(
                                backgroundColor: AppColors.black,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: InteractiveViewer(
                                        maxScale: 5,
                                        child: Image.network(
                                          '$origin$photo',
                                          fit: BoxFit.contain,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.broken_image_outlined,
                                            color: AppColors.onOverlayColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SafeArea(
                                      child: CloseButton(
                                        color: AppColors.onOverlayColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            child: Picture(photo),
                          ),
                      ],
                    ),
                    if (photos.length > 1)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: IconButton.filled(
                          tooltip: c.t('Next photo'),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.overlayColor.withValues(
                              alpha: .45,
                            ),
                            foregroundColor: AppColors.onOverlayColor,
                          ),
                          onPressed: () => gallery.animateToPage(
                            (image + 1) % photos.length,
                            curve: Curves.easeOut,
                            duration: const Duration(milliseconds: 270),
                          ),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ),
                    if (photos.length > 1)
                      PositionedDirectional(
                        bottom: 12,
                        end: 12,
                        child: Chip(
                          label: Text('${image + 1} / ${photos.length}'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            gap,
            Row(
              children: [
                Expanded(
                  child: Text(
                    car.title,
                    style: Theme.of(c).textTheme.headlineSmall,
                  ),
                ),
                Rating(car),
              ],
            ),
            small,
            Text(
              [
                car['year'].toString(),
                if (category != null) c.t(category),
                c.t(car['location']),
              ].join('  ·  '),
              style: TextStyle(color: c.muted),
            ),
            gap,
            Specs(car),
            gap,
            Text(car['description'], style: const TextStyle(height: 1.55)),
            Wrap(
              spacing: 8,
              children: [
                for (final item in car['features'])
                  Chip(label: Text(c.t(item))),
              ],
            ),
            if ((car['problems'] as String?)?.trim().isNotEmpty == true) ...[
              small,
              Panel(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.ratingColor,
                    ),
                    side,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.t('Known problems'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          small,
                          Text(car['problems']),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!owned) ...[
              gap,
              OutlinedButton.icon(
                onPressed: () async {
                  if (!await requireUser(c, ref) || !c.mounted) return;
                  final id = ref.user?['id'];
                  if (id != null && id != car['owner_id']) {
                    c.push('/inquiries/${widget.id}/$id');
                  }
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                label: Text(c.t('Message owner')),
              ),
            ],
            const Heading('Rental rates'),
            Panel(
              child: Column(
                children: [
                  for (final price in {
                    'daily': 'Daily',
                    'weekly': 'Weekly',
                    'monthly': 'Monthly',
                    'deposit': 'Refundable deposit',
                  }.entries)
                    RowInfo(price.value, ref.money(car[price.key])),
                ],
              ),
            ),
            const Heading('Available dates'),
            const Dates(),
            small,
            Text(
              c.t(
                available
                    ? 'Available'
                    : car['available'] == true
                    ? 'Dates are unavailable.'
                    : 'This listing is paused.',
              ),
              style: TextStyle(
                color: available
                    ? (c.dark
                          ? AppColors.availableColor
                          : AppColors.successColor)
                    : (c.dark ? AppColors.ratingColor : AppColors.warningColor),
                fontWeight: FontWeight.bold,
              ),
            ),
            for (final dates in car['busy'])
              RowInfo(
                'Reserved',
                "${date(c, dates[0], year: true)} – ${date(c, dates[1], year: true)}",
              ),
            const Heading('Pickup options'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: Theme.of(c).colorScheme.primary
                            .withValues(alpha: .10),
                        child: Icon(
                          car['delivery']
                              ? Icons.local_shipping_outlined
                              : Icons.directions_car_outlined,
                          color: Theme.of(c).colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      side,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.t(
                                car['delivery']
                                    ? 'Pickup or delivery'
                                    : 'Pickup only',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.t(
                                car['delivery']
                                    ? 'Collect it yourself or have it delivered.'
                                    : 'Collect the car from the listed location.',
                              ),
                              style: TextStyle(fontSize: 12, color: c.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!owned) ...[
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    PickupLocationField(
                      pickup,
                      car['location'],
                      requiredField: false,
                    ),
                  ],
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!owned)
                        OutlinedButton.icon(
                          onPressed: () =>
                              choosePickup(c, pickup, car['location']),
                          icon: const Icon(Icons.map_outlined),
                          label: Text(c.t('Choose on map')),
                        ),
                      TextButton.icon(
                        onPressed: () => guard(c, () {
                          final query = pickup.text.trim();
                          return openUrl(
                            'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query.isEmpty ? car['location'] : query)}',
                          );
                        }),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(c.t('Open Google Maps')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Heading('Rental conditions'),
            Text(
              c.t(
                'Bring your ID and a valid license for self-drive. Cancel before pickup for a full refund. The deposit is returned after completion.',
              ),
            ),
            Remote("vehicles/${widget.id}/reviews", (reviews) {
              final items = records(reviews['data']);
              final ownerReviews = records(reviews['owner_reviews']);
              Widget reviewTile(Json review) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(review['name']),
                subtitle: Text(review['body']),
                trailing: Rating(review),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ownerReviews.isNotEmpty) ...[
                    const Heading('Owner reviews'),
                    if (car['owner_name'] != null)
                      Text(car['owner_name'], style: TextStyle(color: c.muted)),
                    ...ownerReviews.map(reviewTile),
                  ],
                  if (items.isNotEmpty) ...[
                    const Heading('Reviews'),
                    ...items.map(reviewTile),
                  ],
                ],
              );
            }),
          ]),
          bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 10, 20, 14),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        heightFactor: 1,
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Price(car['daily']),
                        ),
                      ),
                    ),
                    side,
                    Expanded(
                      child: Primary(
                        owned
                            ? 'Edit car'
                            : available
                            ? 'Book now'
                            : alternative == null
                            ? 'Explore cars'
                            : 'Next dates',
                        proceed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

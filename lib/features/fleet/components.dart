import '../../core/ui.dart';
import 'domain.dart';

Future<DateTime?> pickDateTime(
  BuildContext c,
  DateTime current,
  DateTime first, {
  DateTime? last,
}) async {
  final limit = last ?? DateTime.now().add(const Duration(days: 730));
  final day = await showDatePicker(
    context: c,
    initialDate: current.isBefore(first)
        ? first
        : current.isAfter(limit)
        ? limit
        : current,
    firstDate: first,
    lastDate: limit,
  );
  if (day == null || !c.mounted) return null;
  final time = await showTimePicker(
    context: c,
    initialTime: TimeOfDay.fromDateTime(current),
  );
  if (time == null) return null;
  final result = day.copyWith(hour: time.hour, minute: time.minute);
  if (!result.isAfter(first) || last != null && result.isAfter(last)) {
    if (c.mounted) {
      toast(
        c,
        result.isAfter(first)
            ? 'Select an earlier return time.'
            : 'Select a later date and time.',
      );
    }
    return null;
  }
  return result;
}

class Dates extends ConsumerWidget {
  const Dates({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(periodProvider);
    Widget part(bool start) => Expanded(
      child: InkWell(
        onTap: () async {
          final next = await pickDateTime(
            context,
            start ? trip.start : trip.end,
            start ? DateTime.now() : trip.start,
            last: start ? null : trip.start.add(const Duration(days: 365)),
          );
          if (next == null || !context.mounted) return;
          final end = start
              ? (trip.end.isAfter(next) &&
                        trip.end.difference(next) <= const Duration(days: 365)
                    ? trip.end
                    : next.add(trip.duration))
              : next;
          ref
              .read(periodProvider.notifier)
              .select(
                DateTimeRange(start: start ? next : trip.start, end: end),
              );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
          child: Row(
            children: [
              if (MediaQuery.sizeOf(context).width > 370) ...[
                Icon(
                  start
                      ? Icons.calendar_today_outlined
                      : Icons.event_available_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 19,
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t(start ? 'Pickup' : 'Return'),
                      style: TextStyle(fontSize: 11, color: context.muted),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      child: Text(
                        date(context, start ? trip.start : trip.end),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Panel(
      padding: 0,
      child:
          MediaQuery.textScalerOf(context).scale(13) > 18 &&
              MediaQuery.sizeOf(context).width < 500
          ? Column(
              children: [
                Row(children: [part(true)]),
                const Divider(height: 1),
                Row(children: [part(false)]),
              ],
            )
          : Row(
              children: [
                part(true),
                Container(width: 1, height: 30, color: context.line),
                part(false),
              ],
            ),
    );
  }
}

class Heart extends ConsumerWidget {
  final int id;
  const Heart(this.id, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(favoritesProvider).value?.contains(id) ?? false;
    return IconButton.filled(
      onPressed: () => guard(context, () async {
        if (!await requireUser(context, ref) || !context.mounted) return;
        await ref.api.post('favorites', {'vehicle_id': id, 'selected': !saved});
        ref.invalidate(favoritesProvider);
      }),
      tooltip: context.t(saved ? 'Remove from favorites' : 'Add to favorites'),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.backgroundColor.withValues(alpha: .95),
        foregroundColor: saved ? AppColors.favoriteColor : AppColors.textColor,
        minimumSize: const Size.square(40),
      ),
      icon: Icon(
        saved ? Icons.favorite : Icons.favorite_border_rounded,
        size: 20,
      ),
    );
  }
}

class Specs extends StatelessWidget {
  final Json v;
  const Specs(this.v, {super.key});
  @override
  Widget build(BuildContext c) {
    Widget spec(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: c.muted),
        const SizedBox(width: 5),
        Text(
          c.t(text),
          style: TextStyle(
            color: c.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    return Wrap(
      runSpacing: 8,
      spacing: 16,
      children: [
        spec(Icons.settings_outlined, v['transmission']),
        spec(
          v['fuel'] == 'Electric'
              ? Icons.electric_bolt
              : Icons.local_gas_station_outlined,
          v['fuel'],
        ),
        spec(Icons.event_seat_outlined, "${v['seats']} ${c.t('seats')}"),
      ],
    );
  }
}

class Rating extends StatelessWidget {
  final Json v;
  const Rating(this.v, {super.key});
  @override
  Widget build(BuildContext c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.star_rounded, color: AppColors.ratingColor, size: 19),
      const SizedBox(width: 2),
      Text(
        double.tryParse(v['rating'].toString())?.toStringAsFixed(1) ??
            c.t('New'),
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
      ),
    ],
  );
}

class Price extends ConsumerWidget {
  final int cents;
  const Price(this.cents, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: ref.money(cents),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        TextSpan(
          text: " / ${context.t('day')}",
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class CarCard extends ConsumerWidget {
  final Json v;
  const CarCard(this.v, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final available = v.availableFor(ref.watch(periodProvider));
    return Panel(
      padding: 0,
      onTap: () => c.push("/vehicle/${v['id']}"),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: carCoverRatio,
                child: Picture(v['images'].first),
              ),
              PositionedDirectional(end: 8, top: 8, child: Heart(v['id'])),
              PositionedDirectional(
                start: 12,
                bottom: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.overlayColor.withValues(alpha: .74),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 3.5,
                          backgroundColor: available
                              ? AppColors.availableColor
                              : AppColors.ratingColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          c.t(available ? 'Available' : 'Unavailable'),
                          style: const TextStyle(
                            color: AppColors.onOverlayColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        v.title,
                        style: Theme.of(c).textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Rating(v),
                  ],
                ),
                small,
                Specs(v),
                Divider(height: 24, color: c.line),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        "${v['year']}  ·  ${c.t(v['location'])}",
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.muted, fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Price(v['daily']),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FleetGrid extends StatelessWidget {
  final List<Json> list;
  const FleetGrid(this.list, {super.key});
  @override
  Widget build(BuildContext context) => list.isEmpty
      ? const Empty('No vehicles found')
      : LayoutBuilder(
          builder: (c, b) {
            final cols = b.maxWidth > 620 ? 2 : 1;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final v in list)
                  SizedBox(
                    width: (b.maxWidth - 16 * (cols - 1)) / cols,
                    child: CarCard(v),
                  ),
              ],
            );
          },
        );
}

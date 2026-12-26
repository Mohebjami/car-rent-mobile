import '../../core/ui.dart';
import 'domain.dart';

class FleetFilters extends ConsumerStatefulWidget {
  final List<Json> fleet;
  final Json initial;
  final String search;

  const FleetFilters({
    required this.fleet,
    required this.initial,
    required this.search,
    super.key,
  });

  @override
  ConsumerState<FleetFilters> createState() => _FleetFiltersState();
}

class _FleetFiltersState extends ConsumerState<FleetFilters> {
  late final draft = Json.of(widget.initial);
  late double ceiling;

  @override
  void initState() {
    super.initState();
    _checkSelections();
  }

  @override
  void didUpdateWidget(FleetFilters oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkSelections();
  }

  List<String> _options(String key) =>
      widget.fleet
          .where(
            (v) =>
                key != 'model' ||
                draft['brand'] == null ||
                v['brand'] == draft['brand'],
          )
          .map((v) => v[key])
          .whereType<String>()
          .toSet()
          .toList()
        ..sort();

  void _checkSelections() {
    ceiling = widget.fleet.fold<double>(
      10000,
      (max, car) => max > car['daily'] ? max : (car['daily'] as num).toDouble(),
    );
    for (final key in ['brand', 'model', 'location', 'transmission', 'fuel']) {
      if (draft[key] != null && !_options(key).contains(draft[key])) {
        draft.remove(key);
      }
    }
    for (final key in ['min', 'max']) {
      if ((draft[key] ?? 0) > ceiling) draft.remove(key);
    }
  }

  void _select(String key, Object? value) {
    if (draft[key] == value) return;
    setState(() {
      draft[key] = value;
      if (key == 'brand') draft.remove('model');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final typography = theme.textTheme.bodyMedium!;
    final range = RangeValues(
      (draft['min'] ?? 0).toDouble(),
      (draft['max'] ?? ceiling).toDouble(),
    );
    final count = filterFleet(widget.fleet, {
      ...draft,
      'search': widget.search,
    }, ref.watch(periodProvider)).length;

    Widget label(String name) => Text(
      context.t(name),
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
    );

    Widget field(String key, String name, {IconData? icon}) {
      final active = draft[key] != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(name),
          small,
          DecoratedBox(
            decoration: BoxDecoration(
              color: active ? accent.withValues(alpha: .08) : context.panel,
              border: Border.all(
                color: active ? accent.withValues(alpha: .55) : context.line,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: draft[key],
                isExpanded: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                borderRadius: BorderRadius.circular(14),
                menuMaxHeight: 320,
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: active ? accent : context.muted,
                ),
                items: [
                  for (final value in [null, ..._options(key)])
                    DropdownMenuItem<String>(
                      value: value,
                      child: Row(
                        children: [
                          if (icon != null) ...[
                            Icon(icon, color: accent, size: 20),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              context.t(value ?? 'All'),
                              overflow: TextOverflow.ellipsis,
                              style: typography.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: context.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) => _select(key, value),
              ),
            ),
          ),
        ],
      );
    }

    Widget choices(String key, String name, Map<Object, String> options) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label(name),
          const SizedBox(height: 4),
          Wrap(
            spacing: 7,
            children: [
              for (final entry in <Object?, String>{
                null: 'All',
                ...options,
              }.entries)
                ChoiceChip(
                  label: Text(context.t(entry.value)),
                  showCheckmark: false,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 7),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 7,
                  ),
                  labelStyle: typography.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: draft[key] == entry.key
                        ? AppColors.onMainColor
                        : context.ink,
                  ),
                  selected: draft[key] == entry.key,
                  onSelected: (_) => _select(key, entry.key),
                ),
            ],
          ),
        ],
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 10, 8),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, color: accent, size: 23),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    context.t('Filters'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFamily: typography.fontFamily,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{}),
                  child: Text(context.t('Reset filters')),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: context.line),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      label('Daily price'),
                      Text(
                        '${ref.money(range.start)} – ${ref.money(range.end)}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      inactiveTrackColor: context.line,
                      trackHeight: 5,
                      activeTickMarkColor: Colors.transparent,
                      inactiveTickMarkColor: Colors.transparent,
                    ),
                    child: RangeSlider(
                      max: ceiling,
                      divisions: 100,
                      values: range,
                      onChanged: (r) => setState(() {
                        draft['min'] = r.start == 0 ? null : r.start.round();
                        draft['max'] = r.end == ceiling ? null : r.end.round();
                      }),
                    ),
                  ),
                  small,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: field('brand', 'Brand')),
                      side,
                      Expanded(child: field('model', 'Model')),
                    ],
                  ),
                  gap,
                  field(
                    'location',
                    'Location',
                    icon: Icons.location_on_outlined,
                  ),
                  gap,
                  choices('transmission', 'Transmission', {
                    for (final v in _options('transmission')) v: v,
                  }),
                  small,
                  choices('fuel', 'Fuel', {
                    for (final v in _options('fuel')) v: v,
                  }),
                  small,
                  choices('available', 'Availability', const {
                    true: 'Available',
                    false: 'Unavailable',
                  }),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: context.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: FilledButton(
              onPressed: () => Navigator.pop(context, draft),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      context.t('Show cars'),
                      style: TextStyle(fontFamily: typography.fontFamily),
                    ),
                  ),
                  side,
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: AppColors.onMainColor.withValues(alpha: .2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontFamily: typography.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

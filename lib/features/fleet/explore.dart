import '../../core/ui.dart';
import 'components.dart';
import 'domain.dart';

class BrowseState extends Notifier<Json> {
  @override
  Json build() => {};
  void remember(Json filters, String search) {
    state = {...filters, 'search': search};
  }
}

final browseProvider = NotifierProvider<BrowseState, Json>(BrowseState.new);

class Explore extends ConsumerStatefulWidget {
  final Map<String, String> query;
  const Explore(this.query, {super.key});
  @override
  ConsumerState<Explore> createState() => _ExploreState();
}

class _ExploreState extends ConsumerState<Explore> {
  final text = TextEditingController();
  late Json filter;

  void remember() =>
      ref.read(browseProvider.notifier).remember(filter, text.text);

  void update(VoidCallback change) {
    setState(change);
    remember();
  }

  void reset() => update(() {
    text.clear();
    filter = {};
  });

  @override
  void initState() {
    super.initState();
    final query = widget.query;
    if (query.isEmpty || query.containsKey('filters')) {
      filter = Json.of(ref.read(browseProvider));
      text.text = filter.remove('search') ?? '';
    } else {
      filter = {
        if (query['brand'] != null) 'brand': query['brand'],
        if (query['category'] != null)
          'category_id': int.tryParse(query['category']!),
        if (query['location'] != null) 'location': query['location'],
        if (query.containsKey('featured')) 'featured': true,
        if (query.containsKey('available')) 'available': true,
      };
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      remember();
      if (query.containsKey('filters')) filters();
    });
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> filters() async {
    FocusScope.of(context).unfocus();
    final temp = Json.of(filter);
    final selected = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => FractionallySizedBox(
        heightFactor: .89,
        child: Remote('catalog', (data) {
          final fleet = records(data['vehicles']);
          final max = fleet.fold<double>(
            10000,
            (m, v) => m > v['daily'] ? m : (v['daily'] as num).toDouble(),
          );
          for (final key in [
            'brand',
            'model',
            'location',
            'transmission',
            'fuel',
          ]) {
            if (!fleet.any((v) => v[key] == temp[key])) temp.remove(key);
          }
          for (final key in ['min', 'max']) {
            if ((temp[key] ?? 0) > max) temp.remove(key);
          }
          return StatefulBuilder(
            builder: (ctx, change) {
              final range = RangeValues(
                (temp['min'] ?? 0).toDouble(),
                (temp['max'] ?? max).toDouble(),
              );
              return Body([
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.t('Filters'),
                        style: Theme.of(c).textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, <String, dynamic>{}),
                      child: Text(c.t('Reset filters')),
                    ),
                  ],
                ),
                small,
                RowInfo(
                  'Daily price',
                  '${ref.money(range.start)} – ${ref.money(range.end)}',
                ),
                RangeSlider(
                  min: 0,
                  max: max,
                  divisions: 100,
                  values: range,
                  onChanged: (r) => change(() {
                    temp['min'] = r.start == 0 ? null : r.start.round();
                    temp['max'] = r.end == max ? null : r.end.round();
                  }),
                ),
                for (final pair in {
                  'brand': 'Brand',
                  'model': 'Model',
                  'location': 'Location',
                  'transmission': 'Transmission',
                  'fuel': 'Fuel',
                }.entries)
                  Pick<String>(
                    pair.value,
                    temp[pair.key],
                    {
                      for (final v in fleet)
                        if (pair.key != 'model' ||
                            temp['brand'] == null ||
                            v['brand'] == temp['brand'])
                          v[pair.key]: v[pair.key],
                    },
                    (value) => change(() {
                      temp[pair.key] = value;
                      if (pair.key == 'brand') temp.remove('model');
                    }),
                    any: true,
                  ),
                Pick<bool>(
                  'Availability',
                  temp['available'],
                  const {true: 'Available', false: 'Unavailable'},
                  (v) => change(() => temp['available'] = v),
                  any: true,
                ),
                Primary('Show cars', () async => Navigator.pop(ctx, temp)),
              ]);
            },
          );
        }),
      ),
    );
    if (selected != null && mounted) {
      selected.removeWhere((_, v) => v == null);
      update(() => filter = selected);
    }
  }

  @override
  Widget build(BuildContext c) {
    final dates = ref.watch(periodProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(c.t('Explore')),
        actions: [
          if (filter.values.any((v) => v != null))
            TextButton(onPressed: reset, child: Text(c.t('Reset filters'))),
        ],
      ),
      body: Remote('catalog', (data) {
        final list = availableFirst(
          filterFleet(records(data['vehicles']), {
            ...filter,
            'search': text.text,
          }, dates),
          dates,
        );
        final labels = <String, String>{
          if (filter['featured'] == true) 'featured': c.t('Featured cars'),
          for (final key in [
            'brand',
            'model',
            'location',
            'transmission',
            'fuel',
          ])
            if (filter[key] != null) key: c.t(filter[key]),
          if (filter['available'] != null)
            'available': c.t(filter['available'] ? 'Available' : 'Unavailable'),
          if (filter['min'] != null) 'min': '≥ ${ref.money(filter['min'])}',
          if (filter['max'] != null) 'max': '≤ ${ref.money(filter['max'])}',
        };
        return Body(
          [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    autofocus: widget.query.containsKey('search'),
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => update(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: text.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: c.t('Clear search'),
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => update(text.clear),
                            ),
                      hintText: c.t('Search by brand or model'),
                    ),
                  ),
                ),
                side,
                IconButton.filled(
                  onPressed: filters,
                  tooltip: c.t('Filters'),
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
            gap,
            const Dates(),
            if (labels.isNotEmpty) ...[
              small,
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in labels.entries)
                    InputChip(
                      label: Text(entry.value, overflow: TextOverflow.ellipsis),
                      deleteButtonTooltipMessage: c.t('Remove'),
                      onDeleted: () => update(() {
                        filter.remove(entry.key);
                        if (entry.key == 'brand') filter.remove('model');
                      }),
                    ),
                ],
              ),
            ],
            small,
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final cat in <Json>[
                    {'name': 'All', 'id': null},
                    ...records(data['categories']),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text(c.t(cat['name'])),
                        selected: filter['category_id'] == cat['id'],
                        onSelected: (_) =>
                            update(() => filter['category_id'] = cat['id']),
                      ),
                    ),
                ],
              ),
            ),
            Heading("${list.length} ${c.t(list.length == 1 ? 'car' : 'cars')}"),
            FleetGrid(list),
          ],
          refresh: () async {
            final _ = await ref.refresh(catalogProvider.future);
          },
        );
      }),
    );
  }
}

class Favorites extends ConsumerWidget {
  const Favorites({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(c.t('Favorites'))),
    body: SignInGate(
      icon: Icons.favorite_border_rounded,
      message: 'Sign in to save your favorite cars',
      child: Remote(
        'catalog',
        (data) => ref
            .watch(favoritesProvider)
            .when(
              loading: () => const Skeleton(),
              error: (e, s) => Empty(
                errorText(c, e),
                retry: () => ref.invalidate(favoritesProvider),
              ),
              data: (ids) {
                final cars = records(data['vehicles'])
                    .where((v) => ids.contains(v['id']))
                    .toList();
                return cars.isEmpty
                    ? const Empty(
                        'Save a car with the heart button.',
                        icon: Icons.favorite_border,
                      )
                    : Body(
                        [const Dates(), gap, FleetGrid(cars)],
                        refresh: () async {
                          ref.invalidate(favoritesProvider);
                          final _ = await ref.refresh(catalogProvider.future);
                        },
                      );
              },
            ),
      ),
    ),
  );
}

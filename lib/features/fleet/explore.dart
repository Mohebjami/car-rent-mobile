import '../../core/ui.dart';
import 'components.dart';
import 'domain.dart';
import 'filters.dart';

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
    final selected = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (c) => Remote(
        'catalog',
        (data) => FleetFilters(
          fleet: records(data['vehicles']),
          initial: filter,
          search: text.text,
        ),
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

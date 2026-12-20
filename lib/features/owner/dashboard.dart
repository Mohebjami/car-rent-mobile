import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui.dart';
import '../booking/checkout.dart';
import '../booking/trips.dart';
import '../fleet/domain.dart';

class Dashboard extends ConsumerWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final user = ref.watch(accountProvider).value;
    final cars = resourceProvider('owner/vehicles');
    void reload() {
      ref.invalidate(cars);
      ref.invalidate(catalogProvider);
      ref.invalidate(resourceProvider('owner/bookings'));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(c.t('Owner dashboard')),
        actions: [
          IconButton(
            onPressed: () => c.push('/inquiries'),
            tooltip: c.t('Vehicle messages'),
            icon: const Icon(Icons.forum_outlined),
          ),
          IconButton(
            onPressed: () => c.push('/listing'),
            tooltip: c.t('Add car'),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: SignInGate(
        child: Remote('owner/bookings', (bookings) {
          final trips = records(bookings['data']);
          final completed = trips.where((b) => b['status'] == 'completed');
          final revenue = completed.fold<int>(
            0,
            (sum, b) => sum + (b['owner_share'] as int),
          );
          final paid = completed
              .where((b) => b['owner_paid_at'] != null)
              .fold<int>(0, (sum, b) => sum + (b['owner_share'] as int));
          return Body(
            [
              Text(
                user?['business'] ?? user?['name'] ?? '',
                style: Theme.of(c).textTheme.headlineSmall,
              ),
              small,
              Text(
                c.t(
                  user?['verified'] == true
                      ? 'Verified'
                      : 'Awaiting business verification',
                ),
              ),
              gap,
              Panel(
                child: Column(
                  children: [
                    RowInfo('Net earnings', ref.money(revenue)),
                    RowInfo('Paid to you', ref.money(paid)),
                    RowInfo('Payout due', ref.money(revenue - paid)),
                    Text(
                      c.t(
                        'New rentals include a 22% platform commission. Deposits are excluded.',
                      ),
                    ),
                    RowInfo('Completed rentals', completed.length.toString()),
                    RowInfo(
                      'Pending requests',
                      trips
                          .where((b) => b['status'] == 'pending')
                          .length
                          .toString(),
                    ),
                  ],
                ),
              ),
              if (user?['verified'] == true)
                TextButton.icon(
                  onPressed: () => c.push('/owner-payments'),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(c.t('Payment history')),
                ),
              const Heading('Your fleet'),
              Remote('owner/vehicles', (result) {
                final owned = records(result['data']);
                final pending = owned
                    .where((v) => v['approved'] != true)
                    .length;
                return Column(
                  children: [
                    if (pending > 0) ...[
                      Panel(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.schedule_send_outlined,
                              color: AppColors.mainColor,
                            ),
                            side,
                            Expanded(
                              child: Text(
                                '$pending ${c.t('listings waiting for approval. They appear on Explore once an administrator approves them.')}',
                              ),
                            ),
                          ],
                        ),
                      ),
                      gap,
                    ],
                    for (final v in owned) ...[
                      Panel(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 80,
                                    height: 62,
                                    child: Picture(v['images'][0]),
                                  ),
                                ),
                                side,
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        v.title,
                                        style: Theme.of(c)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        c.t(
                                          v['approved']
                                              ? 'Approved'
                                              : 'Awaiting approval',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(child: Text(c.t('Available'))),
                                Switch(
                                  value: v['available'],
                                  onChanged: (value) => guard(c, () async {
                                    await ref.api.post(
                                      "owner/vehicles/${v['id']}/availability",
                                      {'available': value},
                                    );
                                    reload();
                                  }),
                                ),
                                IconButton(
                                  onPressed: () => c.push('/listing', extra: v),
                                  tooltip: c.t('Edit car'),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  onPressed: () => guard(c, () async {
                                    if (await confirm(c, 'Remove vehicle?')) {
                                      await ref.api.delete(
                                        "owner/vehicles/${v['id']}",
                                      );
                                      reload();
                                    }
                                  }),
                                  tooltip: c.t('Remove vehicle?'),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      gap,
                    ],
                    Primary('Add car', () async {
                      await c.push('/listing');
                    }, icon: Icons.add),
                  ],
                );
              }),
              const Heading('Rental history'),
              if (trips.isEmpty) const Empty('No bookings yet'),
              for (final b in trips) ...[TripRow(b), gap],
            ],
            refresh: () async {
              reload();
              final _ = await ref.refresh(accountProvider.future);
            },
          );
        }),
      ),
    );
  }
}

class Listing extends ConsumerStatefulWidget {
  final Json? car;
  const Listing(this.car, {super.key});
  @override
  ConsumerState<Listing> createState() => _ListingState();
}

class _ListingState extends ConsumerState<Listing> {
  final form = GlobalKey<FormState>();
  static const fields = {
    'brand': 'Brand',
    'model': 'Model',
    'year': 'Year',
    'seats': 'Seats',
    'location': 'Location',
    'daily': 'Daily',
    'weekly': 'Weekly',
    'monthly': 'Monthly',
    'deposit': 'Deposit',
    'features': 'Features, separated by commas',
    'description': 'Description',
    'problems': 'Known problems (optional)',
  };
  static const rates = ['daily', 'weekly', 'monthly', 'deposit'];
  final photos = <XFile>[];
  final Map<String, ImageProvider> previews = {};
  final docs = <XFile>[];
  static const priceLimits = {
    'daily': 1000000,
    'weekly': 7000000,
    'monthly': 30000000,
    'deposit': 5000000,
  };

  String? validateInput(String key, String value) {
    if (rates.contains(key)) {
      final price = double.tryParse(value);
      if (price == null ||
          !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value) ||
          price < (key == 'deposit' ? 0 : 1) ||
          price > priceLimits[key]!) {
        return 'Invalid price';
      }
      final previous = {'weekly': 'daily', 'monthly': 'weekly'}[key];
      if (previous != null &&
          price < (double.tryParse(inputs[previous]!.text) ?? 0)) {
        return key == 'weekly'
            ? 'Weekly price must cover at least one day.'
            : 'Monthly price must cover at least one week.';
      }
    }
    if (key == 'seats' || key == 'year') {
      final number = int.tryParse(value);
      if (number == null ||
          (key == 'seats'
              ? number < 1 || number > 18
              : number < 1980 || number > DateTime.now().year + 1)) {
        return 'Invalid number';
      }
    }
    return null;
  }

  late final inputs = <String, TextEditingController>{
    for (final key in fields.keys)
      key: TextEditingController(text: initial(key)),
  };
  String initial(String key) {
    final value = widget.car?[key];
    if (value == null) return '';
    if (value is List) return value.join(', ');
    if (rates.contains(key)) return (value / 100).toStringAsFixed(2);
    return value.toString();
  }

  late String fuel = widget.car?['fuel'] ?? 'Petrol',
      transmission = widget.car?['transmission'] ?? 'Automatic';
  late int? category = widget.car?['category_id'];
  late bool delivery = widget.car?['delivery'] == true;
  @override
  void dispose() {
    for (final field in inputs.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!validateFields(form)) return;
    if (category == null) throw const FormatException('Select category');
    if (photos.isEmpty && widget.car == null) {
      throw const FormatException('Select photos');
    }
    if (docs.isEmpty && widget.car == null) {
      throw const FormatException('Select car documents');
    }
    final data = FormData.fromMap({
      'category_id': category,
      'delivery': delivery ? 1 : 0,
      'fuel': fuel,
      'transmission': transmission,
      for (final item in inputs.entries)
        if (item.key != 'features')
          item.key: rates.contains(item.key)
              ? (double.parse(item.value.text) * 100).round()
              : item.value.text.trim(),
    });
    for (final feature in inputs['features']!.text.split(',')) {
      if (feature.trim().isNotEmpty) {
        data.fields.add(MapEntry('features[]', feature.trim()));
      }
    }
    for (final file in photos) {
      data.files.add(MapEntry('images[]', await photoFile(file)));
    }
    for (final file in docs) {
      data.files.add(MapEntry('documents[]', await photoFile(file)));
    }
    if (!mounted) return;
    final response = await ref.api.post(
      widget.car == null
          ? 'owner/vehicles'
          : "owner/vehicles/${widget.car!['id']}",
      data,
    );
    if (mounted) {
      ref.invalidate(resourceProvider('owner/vehicles'));
      ref.invalidate(catalogProvider);
      final approved = response['data']?['approved'] == true;
      toast(
        context,
        approved
            ? 'Your car is live on Explore.'
            : 'Car saved. It appears on Explore after admin approval.',
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(c.t(widget.car == null ? 'Add car' : 'Edit car')),
    ),
    body: Remote(
      'catalog',
      (data) => Form(
        key: form,
        child: Body([
          Pick<int>(
            'Category',
            category,
            {
              for (final cat in records(data['categories']))
                cat['id']: cat['name'],
            },
            (v) => setState(() => category = v),
            requiredMessage: 'Select category',
          ),
          Pick<String>('Transmission', transmission, {
            'Automatic': 'Automatic',
            'Manual': 'Manual',
          }, (v) => setState(() => transmission = v!)),
          Pick<String>('Fuel', fuel, {
            for (final k in ['Petrol', 'Diesel', 'Hybrid', 'Electric']) k: k,
          }, (v) => setState(() => fuel = v!)),
          for (final entry in fields.entries) ...[
            if (entry.key == 'daily') const Heading('Prices in AFN'),
            if (entry.key == 'daily')
              Text(
                c.t(
                  'New rentals include a 22% platform commission. Deposits are excluded.',
                ),
              ),
            Field(
              entry.value,
              inputs[entry.key]!,
              lines: ['description', 'problems'].contains(entry.key) ? 3 : 1,
              limit: entry.key == 'problems' ? 1500 : null,
              requiredField: !['features', 'problems'].contains(entry.key),
              type:
                  rates.contains(entry.key) ||
                      ['year', 'seats'].contains(entry.key)
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : null,
              check: (s) => validateInput(entry.key, s),
            ),
          ],
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(c.t('Delivery')),
            value: delivery,
            onChanged: (value) => setState(() => delivery = value),
          ),
          const Heading('Photos'),
          if (widget.car != null && photos.isEmpty) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final path in widget.car!['images'])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 150,
                          height: 100,
                          child: Picture(path),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            small,
          ],
          if (widget.car != null && photos.isNotEmpty)
            Text(
              c.t('Saving replaces the current gallery.'),
              style: TextStyle(color: Theme.of(c).colorScheme.primary),
            ),
          Text(
            c.t('Add up to 8 photos. The first photo is used as the cover.'),
          ),
          small,
          OutlinedButton.icon(
            onPressed: photos.length >= 8
                ? null
                : () => guard(c, () async {
                    await ensureGalleryPermission();
                    final picker = ImagePicker();
                    final remaining = 8 - photos.length;
                    final result = remaining == 1
                        ? <XFile>[
                            ?await picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 88,
                              maxWidth: 2200,
                              requestFullMetadata: false,
                            ),
                          ]
                        : await picker.pickMultiImage(
                            limit: remaining,
                            imageQuality: 88,
                            maxWidth: 2200,
                            requestFullMetadata: false,
                          );
                    for (final file in result) {
                      if (photos.length >= 8) break;
                      if (previews.containsKey(file.path)) continue;
                      if (await file.length() > 5 * 1024 * 1024) {
                        throw const FormatException('File too large');
                      }
                      final image = MemoryImage(await file.readAsBytes());
                      if (!mounted) return;
                      setState(() {
                        previews[file.path] = image;
                        photos.add(file);
                      });
                    }
                  }),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(
              c.t(
                photos.isEmpty
                    ? (widget.car == null ? 'Select photos' : 'Replace photos')
                    : 'Add more photos',
              ),
            ),
          ),
          if (photos.isNotEmpty) ...[
            small,
            Text(
              "${photos.length}/8 ${c.t('photos selected')}",
              style: TextStyle(color: c.muted, fontSize: 12),
            ),
            small,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < photos.length; i++)
                  SizedBox(
                    width: 128,
                    height: 104,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image(
                            image: previews[photos[i].path]!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                          PositionedDirectional(
                            top: 0,
                            end: 0,
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: AppColors.overlayColor
                                    .withValues(alpha: .54),
                                foregroundColor: AppColors.onOverlayColor,
                              ),
                              tooltip: c.t('Remove'),
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setState(
                                () => previews.remove(photos.removeAt(i).path),
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            start: 0,
                            end: 0,
                            bottom: 0,
                            child: Material(
                              color: i == 0
                                  ? AppColors.mainColor
                                  : AppColors.overlayColor.withValues(
                                      alpha: .87,
                                    ),
                              child: InkWell(
                                onTap: i == 0
                                    ? null
                                    : () => setState(
                                        () => photos.insert(
                                          0,
                                          photos.removeAt(i),
                                        ),
                                      ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    c.t(
                                      i == 0 ? 'Cover photo' : 'Set as cover',
                                    ),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: i == 0
                                          ? AppColors.onMainColor
                                          : AppColors.onOverlayColor,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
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
          ],
          gap,
          const Heading('Car documents'),
          Text(
            c.t(
              'Upload vehicle registration or ownership documents (JPG, PNG, or PDF). Required before admin review.',
            ),
          ),
          small,
          for (var i = 0; i < docs.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.description_outlined,
                color: AppColors.mainColor,
              ),
              title: Text(docs[i].name, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                onPressed: () => setState(() => docs.removeAt(i)),
                icon: const Icon(Icons.close),
              ),
            ),
          OutlinedButton.icon(
            onPressed: docs.length >= 8
                ? null
                : () => guard(c, () async {
                    final file = await pickDocument();
                    if (file != null && mounted) {
                      setState(() => docs.add(file));
                    }
                  }),
            icon: const Icon(Icons.upload_file),
            label: Text(
              c.t(docs.isEmpty ? 'Select documents' : 'Add document'),
            ),
          ),
          gap,
          Text(c.t('New or edited cars require approval before publishing.')),
          gap,
          Primary('Save', save),
        ], keepFields: true),
      ),
    ),
  );
}

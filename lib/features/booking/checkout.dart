import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui.dart';
import '../fleet/components.dart';
import '../fleet/domain.dart';
import '../fleet/pickup.dart';

const extraLabels = {
  'driver': 'Driver',
  'insurance': 'Insurance',
  'child_seat': 'Child seat',
  'delivery': 'Delivery',
};
Future<MultipartFile> photoFile(XFile file) async {
  final name = file.name.contains('.') ? file.name : '${file.name}.jpg';
  final path = file.path;
  if (path.isNotEmpty) {
    final length = await file.length();
    if (length == 0) throw const FormatException('File unreadable');
    if (length > 5 * 1024 * 1024) throw const FormatException('File too large');
    return MultipartFile.fromFile(path, filename: name);
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) throw const FormatException('File unreadable');
  if (bytes.length > 5 * 1024 * 1024) {
    throw const FormatException('File too large');
  }
  return MultipartFile.fromBytes(bytes, filename: name);
}

Future<XFile?> pickDocument() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
    withData: true,
  );
  final file = result?.files.single;
  if (file == null) return null;
  if (file.size > 5 * 1024 * 1024) {
    throw const FormatException('File too large');
  }
  final name = file.name.isEmpty ? 'document' : file.name;
  if (file.bytes != null) {
    return XFile.fromData(file.bytes!, name: name);
  }
  final path = file.path;
  if (path == null || path.isEmpty) {
    throw const FormatException('File unreadable');
  }
  return XFile(path, name: name);
}

class Breakdown extends ConsumerWidget {
  final Json quote;
  final int extension;
  final bool cancelled;
  const Breakdown(
    this.quote, {
    super.key,
    this.extension = 0,
    this.cancelled = false,
  });
  @override
  Widget build(BuildContext c, WidgetRef ref) => Panel(
    child: Column(
      children: [
        RowInfo(
          "${quote['days']} ${c.t(quote['days'] == 1 ? 'day' : 'days')}",
          ref.money(quote['rental']),
        ),
        for (final e in (quote['extras'] as Map).entries)
          RowInfo(
            extraLabels[e.key] ?? e.key.toString().replaceAll('_', ' '),
            ref.money(e.value),
          ),
        if (quote['discount'] > 0)
          RowInfo(quote['code'], '− ${ref.money(quote['discount'])}'),
        RowInfo('Refundable deposit', ref.money(quote['deposit'])),
        if (extension > 0) RowInfo('Extra days · cash', ref.money(extension)),
        const Divider(),
        RowInfo(
          cancelled ? 'Original total' : 'Total',
          ref.money(quote['total'] + extension),
        ),
        if (!cancelled &&
            (ref.watch(preferencesProvider)["currency"] ?? "USD") != "USD")
          RowInfo(
            'Billed in USD',
            ((quote['total'] + extension) / 100).toStringAsFixed(2),
          ),
      ],
    ),
  );
}

class Checkout extends ConsumerStatefulWidget {
  final int id;
  final String? initialPickup;
  const Checkout(this.id, {super.key, this.initialPickup});
  @override
  ConsumerState<Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends ConsumerState<Checkout> {
  final form = GlobalKey<FormState>();
  final pickup = TextEditingController(),
      dropoff = TextEditingController(),
      promo = TextEditingController();
  final files = <String, XFile>{};
  final documents = GlobalKey();
  bool showMissing = false;
  final services = <String>{};
  bool get selfDrive => !services.contains('driver');
  String method = 'cash', applied = '';
  Future<Json>? quote;
  @override
  void initState() {
    super.initState();
    final car = records(ref.read(catalogProvider).value?['vehicles'])
        .where((v) => v['id'] == widget.id)
        .firstOrNull;
    dropoff.text = car?['location'] ?? '';
    final initialPickup = widget.initialPickup?.trim() ?? '';
    pickup.text = initialPickup.isEmpty ? dropoff.text : initialPickup;
    final code = ref.read(preferencesProvider)['code'];
    if (code != null &&
        records(ref.read(catalogProvider).value?['promotions'])
            .any((offer) => offer['code'] == code)) {
      promo.text = applied = code;
    }
    refresh();
  }

  @override
  void dispose() {
    pickup.dispose();
    dropoff.dispose();
    promo.dispose();
    super.dispose();
  }

  Json payload() {
    final dates = ref.read(periodProvider);
    return {
      'start': dates.start.toUtc().toIso8601String(),
      'end': dates.end.toUtc().toIso8601String(),
      'vehicle_id': widget.id,
      if (services.isNotEmpty) 'services': services.toList(),
      'code': applied,
    };
  }

  void refresh() {
    quote = ref.api.post('quote', payload());
  }

  void applyCode(String code) {
    FocusScope.of(context).unfocus();
    setState(() {
      applied = code.trim().toUpperCase();
      promo.text = applied;
      refresh();
    });
    if (applied.isEmpty) ref.read(preferencesProvider.notifier).set('code', '');
  }

  Future<void> submit(Json price) async {
    if (!validateFields(form)) return;
    if (files['identity'] == null || (selfDrive && files['license'] == null)) {
      setState(() => showMissing = true);
      await Scrollable.ensureVisible(
        documents.currentContext!,
        alignment: .1,
        duration: const Duration(milliseconds: 250),
      );
      return;
    }
    if (promo.text.trim() != applied) {
      throw const FormatException('Apply or clear your code.');
    }
    final data = FormData();
    final body = {
      ...payload(),
      'total': price['total'].toString(),
      'pickup': pickup.text.trim(),
      'dropoff': dropoff.text.trim(),
      'method': method,
    };
    for (final entry in body.entries) {
      final value = entry.value;
      if (value is List) {
        for (final item in value) {
          data.fields.add(MapEntry('${entry.key}[]', item.toString()));
        }
      } else if (value != null) {
        data.fields.add(MapEntry(entry.key, value.toString()));
      }
    }
    for (final entry in files.entries) {
      data.files.add(MapEntry(entry.key, await photoFile(entry.value)));
    }
    if (!mounted) return;
    late final Json booking;
    try {
      booking = (await ref.api.post('bookings', data))['data'];
    } on DioException catch (error) {
      if (mounted && error.response?.statusCode == 409) {
        setState(refresh);
        ref.invalidate(catalogProvider);
      }
      rethrow;
    }
    if (!mounted) return;
    ref.invalidate(resourceProvider('bookings'));
    ref.invalidate(catalogProvider);
    ref.read(preferencesProvider.notifier).set('code', '');
    context.go("/booking/${booking['id']}?new=1");
  }

  @override
  Widget build(BuildContext c) {
    ref.listen(periodProvider, (_, next) => setState(refresh));
    return Scaffold(
      appBar: AppBar(title: Text(c.t('Reserve car'))),
      body: SignInGate(
        child: Remote('catalog', (catalog) {
          final car = records(catalog['vehicles'])
              .where((v) => v['id'] == widget.id)
              .firstOrNull;
          if (car == null) return const Empty('Unavailable');
          final rates = Map<String, num>.from(catalog['services'] ?? {});
          rates.removeWhere(
            (key, _) =>
                !extraLabels.containsKey(key) ||
                (key == 'delivery' && car['delivery'] != true),
          );
          return Form(
            key: form,
            child: Body([
              Text(car.title, style: Theme.of(c).textTheme.headlineSmall),
              gap,
              const Dates(),
              gap,
              PickupLocationField(pickup, car['location']),
              Field('Drop-off location', dropoff),
              if (rates.isNotEmpty)
                ExpansionTile(
                  key: const PageStorageKey('optionalServices'),
                  tilePadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune_rounded, color: blue),
                  title: Text(c.t('Optional services')),
                  subtitle: services.isEmpty
                      ? null
                      : Text(
                          services
                              .map((key) => c.t(extraLabels[key]!))
                              .join(' · '),
                        ),
                  children: [
                    for (final entry in rates.entries)
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: services.contains(entry.key),
                        title: Text(c.t(extraLabels[entry.key]!)),
                        subtitle: Text(
                          entry.key == 'delivery'
                              ? ref.money(entry.value)
                              : "${ref.money(entry.value)} / ${c.t('day')}",
                        ),
                        onChanged: (enabled) => setState(() {
                          if (enabled) {
                            services.add(entry.key);
                            if (!selfDrive) files.remove('license');
                          } else {
                            services.remove(entry.key);
                          }
                          refresh();
                        }),
                      ),
                  ],
                ),
              Heading('Documents', key: documents),
              if (showMissing &&
                  (files['identity'] == null ||
                      (selfDrive && files['license'] == null)))
                Text(
                  c.t('Upload the required documents.'),
                  style: TextStyle(color: Theme.of(c).colorScheme.error),
                ),
              Text(
                c.t(
                  'Upload clear photos up to 5 MB each. Only authorized staff can access them.',
                ),
              ),
              for (final e in {
                'identity': 'Identity document',
                if (selfDrive) 'license': 'Driving license',
              }.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    files.containsKey(e.key)
                        ? Icons.check_circle
                        : Icons.upload_file,
                    color: blue,
                  ),
                  title: Text(c.t(e.value)),
                  subtitle: Text(files[e.key]?.name ?? c.t('Select file')),
                  trailing: files.containsKey(e.key)
                      ? IconButton(
                          onPressed: () => setState(() => files.remove(e.key)),
                          icon: const Icon(Icons.close),
                        )
                      : null,
                  onTap: () => guard(c, () async {
                    final file = await pickDocument();
                    if (file != null && mounted) {
                      setState(() => files[e.key] = file);
                    }
                  }),
                ),
              const Heading('Payment'),
              Pick<String>('Payment method', method, {
                'cash': 'Cash at pickup',
                if (catalog['card'] == true) 'card': 'Card · Stripe',
              }, (v) => setState(() => method = v!)),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Field(
                      'Discount code',
                      promo,
                      requiredField: false,
                      suffix: applied.isEmpty
                          ? null
                          : IconButton(
                              tooltip: c.t('Remove discount'),
                              onPressed: () => applyCode(''),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                  side,
                  OutlinedButton(
                    onPressed: () => applyCode(promo.text),
                    child: Text(c.t('Apply')),
                  ),
                ],
              ),
              FutureBuilder<Json>(
                future: quote,
                builder: (ctx, state) {
                  if (state.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (state.hasError) {
                    return Empty(
                      errorText(c, state.error),
                      retry: () => setState(refresh),
                    );
                  }
                  return Column(
                    children: [
                      Breakdown(state.data!),
                      gap,
                      Text(
                        c.t(
                          method == 'card'
                              ? 'Cancel before pickup for a full refund. Card reservations require payment within 30 minutes.'
                              : 'Pay at pickup, including the refundable deposit. Cancel free before pickup.',
                        ),
                      ),
                      gap,
                      Primary('Confirm reservation', () => submit(state.data!)),
                    ],
                  );
                },
              ),
            ], keepFields: true),
          );
        }),
      ),
    );
  }
}

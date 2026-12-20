import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/ui.dart';

final officeTilesProvider = Provider.autoDispose<TileProvider>(
  (_) => NetworkTileProvider(),
);

class OfficePayment extends ConsumerWidget {
  final Json office;
  const OfficePayment(this.office, {super.key});

  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final point = LatLng(
      (office['latitude'] as num).toDouble(),
      (office['longitude'] as num).toDouble(),
    );
    final approximate = office['approximate'] == true;
    final query = approximate
        ? office['address']
        : '${point.latitude},${point.longitude}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(office['address'], style: Theme.of(c).textTheme.titleMedium),
        if (approximate)
          Text(
            c.t(
              'Approximate map of Herat. Confirm the office location before travelling.',
            ),
          ),
        small,
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 155,
            child: FlutterMap(
              key: ValueKey(point),
              options: MapOptions(
                initialCenter: point,
                initialZoom: approximate ? 12 : 16,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.roadora.roadora',
                  tileProvider: ref.watch(officeTilesProvider),
                  panBuffer: 0,
                ),
                if (!approximate)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          color: AppColors.mainColor,
                          size: 30,
                        ),
                      ),
                    ],
                  ),
                SimpleAttributionLayer.singleLink(
                  text: '© OpenStreetMap contributors',
                  onTap: () => guard(
                    c,
                    () => openUrl('https://www.openstreetmap.org/copyright'),
                  ),
                ),
              ],
            ),
          ),
        ),
        TextButton.icon(
          icon: const Icon(Icons.directions_outlined),
          label: Text(c.t('Open in Maps')),
          onPressed: () => guard(
            c,
            () => openUrl(
              'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}',
            ),
          ),
        ),
      ],
    );
  }
}

class RentalTerms extends StatelessWidget {
  const RentalTerms({super.key});
  @override
  Widget build(BuildContext c) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(c.t('Rental terms and conditions')),
    children: [
      for (final paragraph in [
        'Your booking is under approval until an administrator verifies payment. Cancel before pickup for a full refund. The deposit is returned after completion.',
        'Only approved drivers with a valid licence may drive. Follow traffic laws, use the car lawfully and return it on time in the agreed condition.',
        'During the rental, the renter is responsible for violations, fines, accidents, damage and vehicle breakdowns, subject to applicable law and insurance coverage. Report any incident promptly to the owner and support. Obtain approval before repairs.',
        'Record existing damage at handover. The owner must provide a roadworthy vehicle and disclose known faults. Mandatory rights and liability for pre-existing defects are preserved.',
        'Delivery costs 20 AFN per straight-line kilometre from the office. Approved extensions are paid in cash on return.',
        '$appName keeps 22% of completed rental charges after discounts, including services and extensions. The owner receives 78%. Refundable deposits are excluded.',
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(c.t(paragraph)),
          ),
        ),
    ],
  );
}

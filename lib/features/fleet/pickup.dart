import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/ui.dart';
import 'locations.dart';

class PickupLocationField extends StatelessWidget {
  final TextEditingController controller;
  final String vehicleLocation;
  final bool requiredField;

  const PickupLocationField(
    this.controller,
    this.vehicleLocation, {
    super.key,
    this.requiredField = true,
  });

  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ValueListenableBuilder(
      valueListenable: controller,
      builder: (c, value, _) => TextFormField(
        controller: controller,
        textDirection: pickupCoordinates(value.text) == null
            ? null
            : TextDirection.ltr,
        keyboardType: TextInputType.streetAddress,
        textInputAction: TextInputAction.done,
        maxLength: 180,
        maxLines: 2,
        minLines: 1,
        decoration: InputDecoration(
          labelText: c.t('Pickup location'),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          hintText: requiredField ? null : c.t(vehicleLocation),
          counterText: '',
          prefixIcon: const Icon(Icons.location_on_outlined),
          suffixIcon: requiredField
              ? IconButton(
                  tooltip: c.t('Choose on map'),
                  onPressed: () => choosePickup(c, controller, vehicleLocation),
                  icon: const Icon(Icons.map_outlined),
                )
              : value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: c.t('Clear pickup location'),
                  onPressed: controller.clear,
                  icon: const Icon(Icons.close),
                ),
        ),
        validator: (value) => requiredField && (value ?? '').trim().isEmpty
            ? c.t('Required')
            : null,
      ),
    ),
  );
}

Future<bool> choosePickup(
  BuildContext c,
  TextEditingController controller,
  String vehicleLocation, {
  bool delivery = false,
}) async {
  FocusScope.of(c).unfocus();
  final input = controller.text.trim();
  final pin = pickupCoordinates(input);
  LatLng? cityOf(String location) {
    final text = location.toLowerCase();
    for (final city in cities.entries) {
      if (text.contains(city.key.toLowerCase()) ||
          text.contains(c.t(city.key).toLowerCase())) {
        return city.value;
      }
    }
    return null;
  }

  final center =
      cityOf(input) ??
      pickupCoordinates(vehicleLocation) ??
      cityOf(vehicleLocation);
  final result = await Navigator.of(c).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PickupMap(pin: pin, center: center, delivery: delivery),
    ),
  );
  if (!c.mounted || result == null) return false;
  controller.text = result;
  return true;
}

final pickupTilesProvider = Provider.autoDispose<TileProvider>(
  (_) => NetworkTileProvider(),
);

class _PickupMap extends ConsumerStatefulWidget {
  final LatLng? pin, center;
  final bool delivery;
  const _PickupMap({
    required this.pin,
    required this.center,
    required this.delivery,
  });

  @override
  ConsumerState<_PickupMap> createState() => _PickupMapState();
}

class _PickupMapState extends ConsumerState<_PickupMap> {
  final map = MapController();
  late LatLng? pin = widget.pin;
  bool locating = false;
  bool reportedError = false;

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    final originalPin = pin;
    setState(() => locating = true);
    await guard(context, () async {
      final point = await currentLocation();
      if (!mounted || pin != originalPin) return;
      map.move(point, 17);
      setState(() => pin = point);
    });
    if (mounted) setState(() => locating = false);
  }

  void zoom(int delta) => map.move(map.camera.center, map.camera.zoom + delta);

  @override
  Widget build(BuildContext c) {
    final point = pin;
    final coordinates = point == null
        ? null
        : '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          c.t(widget.delivery ? 'Delivery destination' : 'Pickup location'),
        ),
        actions: [
          IconButton(
            tooltip: c.t('Use my location'),
            onPressed: locating ? null : locate,
            icon: locating
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
          ),
          side,
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCenter:
                      widget.pin ?? widget.center ?? const LatLng(34, 66),
                  initialZoom: widget.pin != null
                      ? 17
                      : widget.center != null
                      ? 13
                      : 5,
                  minZoom: 3,
                  maxZoom: 19,
                  cameraConstraint: const CameraConstraint.containLatitude(),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, point) => setState(() => pin = point),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.roadora.roadora',
                    tileProvider: ref.watch(pickupTilesProvider),
                    panBuffer: 0,
                    errorTileCallback: (_, _, _) {
                      if (!mounted || reportedError) return;
                      reportedError = true;
                      toast(
                        c,
                        'Map unavailable. You can type the pickup location instead.',
                      );
                    },
                  ),
                  if (point != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          alignment: Alignment.topCenter,
                          width: 48,
                          height: 48,
                          child: const Icon(
                            Icons.location_on,
                            color: AppColors.mainColor,
                            size: 48,
                            shadows: [
                              Shadow(
                                color: AppColors.backgroundColor,
                                blurRadius: 5,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Material(
                        elevation: 2,
                        borderRadius: BorderRadius.circular(14),
                        child: Wrap(
                          direction: Axis.vertical,
                          children: [
                            IconButton(
                              tooltip: c.t('Zoom in'),
                              onPressed: () => zoom(1),
                              icon: const Icon(Icons.add),
                            ),
                            IconButton(
                              tooltip: c.t('Zoom out'),
                              onPressed: () => zoom(-1),
                              icon: const Icon(Icons.remove),
                            ),
                          ],
                        ),
                      ),
                    ),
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
            Padding(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Text(
                      coordinates ?? c.t('Tap the map to place a pin.'),
                      textDirection: coordinates == null
                          ? null
                          : TextDirection.ltr,
                      textAlign: TextAlign.center,
                    ),
                    small,
                    Primary(
                      'Use this location',
                      coordinates == null
                          ? null
                          : () async => Navigator.pop(c, coordinates),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

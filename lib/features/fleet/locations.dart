import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

const cities = {'Herat': LatLng(34.3529, 62.2040)};

Future<void> ensureLocationPermission() async {
  if (kIsWeb) return;
  if (!await Geolocator.isLocationServiceEnabled()) {
    await Geolocator.openLocationSettings();
    throw const FormatException('Enable location services in device settings.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    await Geolocator.openAppSettings();
  }
  if (![
    LocationPermission.always,
    LocationPermission.whileInUse,
  ].contains(permission)) {
    throw const FormatException(
      'Enable location access to use your current location.',
    );
  }
}

Future<LatLng> currentLocation({
  LocationAccuracy accuracy = LocationAccuracy.high,
}) async {
  await ensureLocationPermission();
  final pos = await Geolocator.getCurrentPosition(
    locationSettings: LocationSettings(
      accuracy: accuracy,
      timeLimit: const Duration(seconds: 15),
    ),
  );
  return LatLng(pos.latitude, pos.longitude);
}

Future<String> nearestCity() async {
  final pos = await currentLocation(accuracy: LocationAccuracy.low);
  double distance(LatLng city) => Geolocator.distanceBetween(
    pos.latitude,
    pos.longitude,
    city.latitude,
    city.longitude,
  );
  return cities.entries
      .reduce((a, b) => distance(a.value) < distance(b.value) ? a : b)
      .key;
}

LatLng? pickupCoordinates(String text) {
  final parts = text.split(',');
  if (parts.length != 2) return null;
  final lat = double.tryParse(parts.first);
  final lng = double.tryParse(parts.last);
  // Web Mercator's latitude limit, rounded to the precision of a saved pin.
  if (lat != null &&
      lng != null &&
      lat.abs() <= 85.051129 &&
      lng.abs() <= 180) {
    return LatLng(lat, lng);
  }
  return null;
}

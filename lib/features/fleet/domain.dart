import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';

const carCoverRatio = 1.94;
const carGalleryRatio = 1.55;

class RentalPeriod extends Notifier<DateTimeRange> {
  @override
  DateTimeRange build() {
    final pickup = DateUtils.dateOnly(DateTime.now())
        .add(const Duration(days: 1, hours: 10));
    return DateTimeRange(
      start: pickup,
      end: pickup.add(const Duration(days: 3)),
    );
  }

  void select(DateTimeRange range) => state = range;
}

final periodProvider = NotifierProvider<RentalPeriod, DateTimeRange>(
  RentalPeriod.new,
);

extension VehicleData on Json {
  String get title => "${this['brand']} ${this['model']}";
  bool availableFor(DateTimeRange period) {
    if (this['available'] != true) return false;
    return !(this['busy'] as List? ?? []).any(
      (dates) =>
          period.start.isBefore(DateTime.parse(dates[1])) &&
          period.end.isAfter(DateTime.parse(dates[0])),
    );
  }

  DateTimeRange? nextOpenPeriod(DateTimeRange requested) {
    if (this['available'] != true) return null;
    var start = requested.start;
    final periods = [
      for (final dates in this['busy'] as List? ?? [])
        DateTimeRange(
          start: DateTime.parse(dates[0]).toLocal(),
          end: DateTime.parse(dates[1]).toLocal(),
        ),
    ]..sort((a, b) => a.start.compareTo(b.start));
    for (final busy in periods) {
      if (!start.add(requested.duration).isAfter(busy.start)) break;
      if (busy.end.isAfter(start)) start = busy.end;
    }
    if (start.isAfter(DateTime.now().add(const Duration(days: 730)))) {
      return null;
    }
    return DateTimeRange(start: start, end: start.add(requested.duration));
  }
}

List<Json> availableFirst(
  Iterable<Json> fleet,
  DateTimeRange period, {
  String? city,
}) {
  final nearby = <Json>[], other = <Json>[], unavailable = <Json>[];
  for (final vehicle in fleet) {
    if (!vehicle.availableFor(period)) {
      unavailable.add(vehicle);
    } else if (vehicle['location'] == city) {
      nearby.add(vehicle);
    } else {
      other.add(vehicle);
    }
  }
  return [...nearby, ...other, ...unavailable];
}

List<Json> filterFleet(List<Json> fleet, Json filter, DateTimeRange range) {
  final terms = (filter['search'] ?? '').toString().toLowerCase().trim().split(
    RegExp(r'\s+'),
  );
  return fleet.where((v) {
    final description = "${v.title} ${v['location']} ${v['year']}"
        .toLowerCase();
    if (!terms.every(description.contains)) return false;
    if (filter['featured'] == true && v['featured'] != true) return false;
    for (final k in [
      'brand',
      'model',
      'location',
      'fuel',
      'transmission',
      'category_id',
    ]) {
      if (filter[k] != null && filter[k] != v[k]) return false;
    }
    if (v['daily'] < (filter['min'] ?? 0) ||
        v['daily'] > (filter['max'] ?? double.infinity)) {
      return false;
    }
    return filter['available'] == null ||
        filter['available'] == v.availableFor(range);
  }).toList();
}

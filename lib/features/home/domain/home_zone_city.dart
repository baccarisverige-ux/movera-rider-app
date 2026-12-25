import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:movera_rider/core/config/rider_zones.dart';

/// Item 9: the city a refused-location map opens at, per zone country.
const LatLng homeStockholm = LatLng(59.3293, 18.0686);
const LatLng homeParis = LatLng(48.8566, 2.3522);

/// Item 9: Stockholm for a Swedish zone, Paris for a French one, else the
/// middle of the zone's box.
LatLng homeZoneCity(RiderZone zone) => switch (zone.country?.toUpperCase()) {
  'SE' => homeStockholm,
  'FR' => homeParis,
  _ => LatLng((zone.south + zone.north) / 2, (zone.west + zone.east) / 2),
};

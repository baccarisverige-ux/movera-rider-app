import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/domain/approx_road_km.dart';

/// Plan your ride step 5e: the rows' approximate road km to [point]
/// ([address]), from what Choose your ride priced; no network call.
double? placeRoadKm({
  required GeoPoint? here,
  required GeoPoint? point,
  required String address,
}) => approxRoadKm(
  here: here,
  place: point,
  saved: PlaceRoadRatioStore.shared.entryFor(address),
);

/// Reads the saved road km from the device (prefs only).
Future<void> loadPlaceRoads() => PlaceRoadRatioStore.shared.load();

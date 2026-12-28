import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/location/ride_position_stream.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/core/storage/rider_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

/// Screens talk to this, never to Geolocator.
class LocationRepository {
  const LocationRepository({bool? isWeb}) : _isWeb = isWeb;

  final bool? _isWeb;

  /// Whether the browser's geolocation backs this repository.
  bool get isWeb => _isWeb ?? kIsWeb;

  /// Where the app keeps its own last good high-accuracy fix (Batch 10
  /// Phase 110). Coordinates only; used solely as a map-camera hint.
  static const lastGoodFixKey = RiderKeys.lastGoodFix;

  /// rider-r4-41: the zone id of the last good fix (a country, never a
  /// position). A device setting like the app language: the session wipe
  /// keeps it, so a cold start after sign-out still speaks the zone's
  /// default language instead of the home zone's.
  static const lastZoneKey = 'movera.location.last_zone.v1';

  /// Owner decision "Home map start" (2026-11-07, like the driver app): the
  /// last good fix of this app session, in memory, so a Home built again
  /// (back from a trip, after a sign-in) opens its map there at once.
  /// Forgotten with [clearLastGoodFix] when the session ends.
  static GeoPoint? get sessionFix => _sessionFix;
  static GeoPoint? _sessionFix;

  /// Remembers [point] as this session's last good fix ([sessionFix]).
  static void noteSessionFix(GeoPoint point) {
    if (point.isValid) _sessionFix = point;
  }

  @visibleForTesting
  static void debugForgetSessionFix() => _sessionFix = null;

  Future<bool> isLocationServiceEnabled() {
    return Geolocator.isLocationServiceEnabled();
  }

  Future<LocationPermission> checkPermission() {
    return Geolocator.checkPermission();
  }

  /// Job 19: a blocked rider is never asked for the location (set by the app).
  static bool Function() mayAsk = () => true;

  /// rider-r4-21 / rider-r4-42: geolocator_web runs a bare
  /// getCurrentPosition() and answers deniedForever for *any* failure (the
  /// prompt dismissed, no position, a timeout). Only the Permissions API
  /// saying 'denied' is a real block, so the web answer is read again:
  /// 'prompt' is denied (ask again), 'granted' means the fix itself failed
  /// and the caller's position request reports it as unavailable.
  Future<LocationPermission> requestPermission() async {
    if (!mayAsk()) return checkPermission();
    final requested = await Geolocator.requestPermission();
    // v0.18.193 (contract.json#diagnosticTrace, area perm): never a place.
    TraceLog.instance.record('perm', 'location', {'state': requested.name});
    if (!isWeb || requested != LocationPermission.deniedForever) {
      return requested;
    }
    try {
      return await Geolocator.checkPermission();
    } catch (_) {
      return requested;
    }
  }

  /// rider-u114: the purpose key of the iOS temporary full accuracy prompt;
  /// it names an entry of NSLocationTemporaryUsageDescriptionDictionary in
  /// ios/Runner/Info.plist (text in the InfoPlist.strings files).
  static const precisePurposeKey = 'PickupPrecision';

  /// rider-u114: whether the rider allowed only approximate location
  /// (iOS "Precise: Off", Android "Approximate"). Such a fix can be hundreds
  /// of metres off, so it is never used as the pickup. Always false on the
  /// web (browsers have no approximate mode) and when the plugin cannot say.
  Future<bool> isApproximateOnly() async {
    if (isWeb) return false;
    try {
      return await Geolocator.getLocationAccuracy() ==
          LocationAccuracyStatus.reduced;
    } catch (_) {
      return false;
    }
  }

  /// rider-u114: asks for precise location. iOS shows the temporary full
  /// accuracy prompt (for this app session; the rider can make it permanent
  /// in Settings). Android asks for fine location again, which shows the
  /// "Precise" upgrade dialog; when that changes nothing (refused before),
  /// the app's settings page opens instead. Resolves with whether precise
  /// location is on now.
  Future<bool> requestPreciseLocation() async {
    if (isWeb) return true;
    if (!mayAsk()) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        return await Geolocator.requestTemporaryFullAccuracy(
              purposeKey: precisePurposeKey,
            ) ==
            LocationAccuracyStatus.precise;
      }
      await Geolocator.requestPermission();
      if (!await isApproximateOnly()) return true;
      await Geolocator.openAppSettings();
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    return Geolocator.getCurrentPosition(
      locationSettings:
          locationSettings ??
          const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  /// The OS's cached last position (Android/iOS), typically near-instant.
  ///
  /// Web: always null — geolocator_web throws `UnsupportedError` for this
  /// call. Any plugin error also yields null. Coarse and possibly old: a
  /// camera hint, never a pickup. Owner round 1: Home also draws its first
  /// puck here until the accurate fix lands (the app's own saved fix is
  /// still wiped on sign-out, see [clearLastGoodFix]).
  Future<GeoPoint?> lastKnownFix() async {
    if (kIsWeb) return null;
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      final point = GeoPoint(position.latitude, position.longitude);
      return point.isValid ? point : null;
    } catch (_) {
      return null;
    }
  }

  /// The app's own last good fix, saved by [saveLastGoodFix]. Works on every
  /// platform, including web. Null on first run or unreadable data.
  Future<GeoPoint?> readLastGoodFix() async => (await _readSavedFix())?.point;

  /// A2 SOS place (contract sosPlaceTime, working name Before0_18_NEXT): the
  /// same fix with the time the phone MEASURED it and its own width, for a
  /// caller that says when and how exactly the rider was there (an SOS, a
  /// Ride Check report). A fix saved by an older app has only the time it was
  /// saved (right after it was measured): that time is used. Null without a
  /// readable time: such a place is never sent as if it were taken now.
  /// [accuracyM] is null when the width is not known (also 0 or less).
  static Future<({GeoPoint point, DateTime measuredAt, double? accuracyM})?>
  readLastGoodFixAndTime() async {
    final fix = await _readSavedFix();
    final measuredAt = fix?.measuredAt;
    if (fix == null || measuredAt == null) return null;
    return (point: fix.point, measuredAt: measuredAt, accuracyM: fix.accuracyM);
  }

  static Future<({GeoPoint point, DateTime? measuredAt, double? accuracyM})?>
  _readSavedFix() async {
    try {
      final prefs = await PreferencesStore.load();
      final raw = prefs.getString(lastGoodFixKey);
      if (raw == null) return null;
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final lat = (map['lat'] as num?)?.toDouble();
      final lng = (map['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      final point = GeoPoint(lat, lng);
      if (!point.isValid) return null;
      DateTime? time(Object? raw) =>
          raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
      final width = map['accuracyM'];
      return (
        point: point,
        measuredAt: time(map['measuredAt']) ?? time(map['savedAt']),
        accuracyM: width is num && width > 0 && width.isFinite
            ? width.toDouble()
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Remembers a successful high-accuracy fix for the next cold start.
  /// Best effort: a storage failure never affects location itself.
  ///
  /// A2 SOS place: [measuredAt] is when the phone measured it and
  /// [accuracyM] its width in metres (left out when not known or 0 or less);
  /// an SOS sends them with the place (see [readLastGoodFixAndTime]).
  Future<void> saveLastGoodFix(
    GeoPoint point, {
    DateTime? measuredAt,
    double? accuracyM,
  }) async {
    if (!point.isValid) return;
    try {
      final prefs = await PreferencesStore.load();
      await prefs.setString(
        lastGoodFixKey,
        jsonEncode({
          'lat': point.latitude,
          'lng': point.longitude,
          'savedAt': DateTime.now().toUtc().toIso8601String(),
          if (measuredAt != null)
            'measuredAt': measuredAt.toUtc().toIso8601String(),
          if (accuracyM != null && accuracyM.isFinite && accuracyM > 0)
            'accuracyM': accuracyM,
        }),
      );
      await prefs.setString(
        lastZoneKey,
        RiderZones.at(point.latitude, point.longitude).id,
      );
    } catch (_) {
      // Best effort only.
    }
  }

  /// The zone of the last good fix ever saved on this device, kept across
  /// sign-out. Null when none was saved or it is unreadable.
  static Future<RiderZone?> readLastZone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return RiderZones.byId(prefs.getString(lastZoneKey));
    } catch (_) {
      return null;
    }
  }

  /// Forgets the app's last good fix (not [lastZoneKey]). Called when a session ends (sign-out
  /// and session expiry) so the next person using a shared or handed-down
  /// phone never sees the previous rider's last position. Best effort.
  /// False when the saved position could not be removed (UserDataWipe then
  /// keeps the previous rider recorded and wipes again).
  static Future<bool> clearLastGoodFix() async {
    _sessionFix = null;
    StartWarmup.forget();
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(lastGoodFixKey);
    } catch (_) {
      // Best effort only.
      return false;
    }
  }

  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    // While the rider's place goes to the driver there is one stream for all.
    if (RidePositionStream.running case final ride?) return ride;
    return RidePositionStream.front = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    );
  }

  /// The place while the driver comes, also with the app away
  /// ([RidePositionStream]). Start it only while the app is in front.
  static Stream<Position> ridePositionStream({
    required String noticeTitle,
    required String noticeText,
  }) => RidePositionStream.open(
    RidePositionStream.settingsFor(
      platform: defaultTargetPlatform,
      noticeTitle: noticeTitle,
      noticeText: noticeText,
    ),
  );

  static void reopenRidePositionStream() => RidePositionStream.reopen();

  static void closeRidePositionStream() => RidePositionStream.close();

  double distanceBetween(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }
}

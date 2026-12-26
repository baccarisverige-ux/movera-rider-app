import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/animation.dart' show Curve;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/camera_mode.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/maps/map_provider.dart';
import 'package:movera_rider/core/maps/marker_store.dart';

class _OwnedMap {
  const _OwnedMap(this.owner, this.controller);
  final String owner;
  final GoogleMapController? controller;
}

class GoogleMapProvider implements MapProvider {
  final List<_OwnedMap> _owners = [];
  final MarkerStore markers = MarkerStore();
  final Map<String, List<GeoPoint>> routes = {};
  int generation = 0;
  CameraMode mode = CameraMode.followUser;
  void Function(String? owner, int generation)? onOwnerDebug;

  /// Tests: told about every [moveCamera] / [animateCamera] request and the
  /// owner it would move, before the active map is checked.
  @visibleForTesting
  void Function(String? owner, GeoPoint target)? debugOnCameraCommand;

  /// Tests: told about every [fitBounds] request and the owner it would
  /// frame, before the active map is checked.
  @visibleForTesting
  void Function(String? owner, GeoPoint a, GeoPoint b)? debugOnFitBounds;

  /// Tests: the [fitBounds] duration asked for by the latest request (set
  /// before [debugOnFitBounds] is told).
  @visibleForTesting
  Duration? debugLastFitDuration;

  /// Tests: the [fitBounds] curve asked for by the latest request.
  @visibleForTesting
  Curve? debugLastFitCurve;

  /// Tests: every place asked for by [placePose].
  @visibleForTesting
  void Function(CameraPosition pose)? debugOnPlacePose;

  GoogleMapController? get controller =>
      _owners.isEmpty ? null : _owners.last.controller;

  /// Whether the rider moved the active map by hand since the app last
  /// recentred it. Automatic framings (a late road route) leave it alone.
  bool get movedByHand {
    final map = controller;
    return map != null && mapViewOf(map).movedByHandAt != null;
  }

  String? get activeOwner => _owners.isEmpty ? null : _owners.last.owner;

  List<String> get ownerStack =>
      _owners.map((item) => item.owner).toList(growable: false);

  void attach(GoogleMapController controller, {String owner = 'map'}) {
    _push(owner, controller);
  }

  /// Test hook for owner/generation without a plugin controller.
  @visibleForTesting
  void debugAttach(String owner) => _push(owner, null);

  void _notifyOwner() => onOwnerDebug?.call(activeOwner, generation);

  void _push(String owner, GoogleMapController? controller) {
    generation += 1;
    _owners.removeWhere((item) => item.owner == owner);
    _owners.add(_OwnedMap(owner, controller));
    _notifyOwner();
  }

  /// Release this owner's controller wherever it sits in the stack.
  ///
  /// A background route can dispose after a newer map has become current.
  /// Keeping that stale owner underneath the live map lets its dead controller
  /// become active again when the newer map later detaches.
  void detach({String owner = 'map'}) {
    if (_owners.isEmpty) return;
    final activeBefore = activeOwner;
    final before = _owners.length;
    _owners.removeWhere((item) => item.owner == owner);
    if (_owners.length == before) return;
    if (activeOwner != activeBefore) _notifyOwner();
  }

  /// Camera pose for [target] at [zoom] on the active map, tilted for the
  /// zoom unless that map stays flat.
  CameraPosition _pose(GeoPoint target, double zoom, double bearing) {
    final map = controller;
    final tilt = map == null ? tiltForZoom(zoom) : mapViewOf(map).tiltFor(zoom);
    return CameraPosition(
      target: LatLng(target.latitude, target.longitude),
      zoom: zoom,
      bearing: bearing,
      tilt: tilt,
    );
  }

  /// Whether a camera command may run on [map] now. An automatic
  /// ([follow]) update leaves a map the rider holds or just moved alone; a
  /// requested one takes it back.
  bool _mayMove(GoogleMapController map, bool follow) {
    final view = mapViewOf(map);
    if (follow ? view.heldByRider : view.touching) return false;
    view.movedByFingerAt = null;
    if (follow) return true;
    view.movedByHandAt = null;
    return true;
  }

  @override
  Future<void> moveCamera(GeoPoint target, {double zoom = 15}) async {
    debugOnCameraCommand?.call(activeOwner, target);
    final map = controller;
    if (map == null || !_mayMove(map, true)) return;
    await placeCameraAt(map, _pose(target, zoom, 0));
  }

  @override
  Future<void> animateCamera(
    GeoPoint target, {
    double zoom = 15,
    double bearing = 0,
    bool follow = false,
  }) async {
    debugOnCameraCommand?.call(activeOwner, target);
    final map = controller;
    if (map == null || !_mayMove(map, follow)) return;
    await easeCameraTo(
      map,
      _pose(target, zoom, bearing),
      duration: follow ? cameraEaseDuration : cameraFlightDuration,
    );
  }

  /// Plan job 11: the pose [fitBounds] would fly to for this frame of the
  /// route (padding 0), without moving anything; null: no map, or its size
  /// is not known yet.
  CameraPosition? fitPose(GeoPoint southwest, GeoPoint northeast) {
    final map = controller;
    if (map == null) return null;
    final view = mapViewOf(map);
    final size = view.size;
    if (size == null) return null;
    return tiltedFitCamera(
      southwest: LatLng(southwest.latitude, southwest.longitude),
      northeast: LatLng(northeast.latitude, northeast.longitude),
      width: size.width,
      height: size.height,
      padding: 0,
      maxZoom: routeFitMaxZoom,
      tilted: view.supportsTilt && view.tiltWithZoom,
    );
  }

  /// Plan job 11: the camera at [pose] at once, for a map that goes with a
  /// sheet. A finger on the map wins, and so does a map the rider moved: a
  /// place that still waited for its turn never pulls it back.
  Future<void> placePose(CameraPosition pose) async {
    debugOnPlacePose?.call(pose);
    final map = controller;
    if (map == null) return;
    final view = mapViewOf(map);
    if (view.touching || view.movedByHandAt != null) return;
    await placeCameraAt(map, pose);
  }

  /// Frames both points. When the map's viewport is known the fit is one
  /// continuous move (a flight, or the follow glide when [follow]) to the fitted pose with its zoom's tilt (flat for wide
  /// route overviews, leaning for close ones); otherwise, and on maps that
  /// ignore tilt, it is the plain bounds fit.
  @override
  Future<void> fitBounds(
    GeoPoint a,
    GeoPoint b, {
    double padding = 56,
    bool follow = false,
    Duration? duration,
    Curve? curve,
  }) async {
    debugLastFitDuration = duration;
    debugLastFitCurve = curve;
    debugOnFitBounds?.call(activeOwner, a, b);
    final map = controller;
    if (map == null || !_mayMove(map, follow)) return;
    // Rider job 3: corners across the 180° meridian (west > east, the
    // short way round) pass through in order; tiltedFitCamera handles them.
    // Any other pair is ordered as before (callers may pass two points).
    final crosses =
        a.longitude > b.longitude && a.longitude - b.longitude > 180;
    final southwest = LatLng(
      a.latitude < b.latitude ? a.latitude : b.latitude,
      crosses ? a.longitude : math.min(a.longitude, b.longitude),
    );
    final northeast = LatLng(
      a.latitude > b.latitude ? a.latitude : b.latitude,
      crosses ? b.longitude : math.max(a.longitude, b.longitude),
    );
    final view = mapViewOf(map);
    final size = view.size;
    // R-007: a raster web map gets the same computed flat pose instead of
    // Google's own fitBounds. On the live web the select-ride map is a
    // reused (pooled) map: fitBounds updated its camera state but the map
    // kept painting the pickup until the next real camera move, so a long
    // route (city -> airport) never showed. A pose sent by moveCamera paints.
    if (size != null) {
      final fitted = tiltedFitCamera(
        southwest: southwest,
        northeast: northeast,
        width: size.width,
        height: size.height,
        padding: padding,
        maxZoom: routeFitMaxZoom,
        tilted: view.supportsTilt && view.tiltWithZoom,
      );
      if (fitted != null) {
        // A requested fit (the route overview) is a flight that lands on
        // time; a follow refit (the trip map) glides.
        await easeCameraTo(
          map,
          fitted,
          duration:
              duration ?? (follow ? cameraEaseDuration : cameraFlightDuration),
          curve: duration == null ? null : curve,
        );
        return;
      }
    }
    if (boundsFitPastStreetZoom(southwest, northeast, padding: padding)) {
      // N6: the plain bounds fit has no zoom ceiling and takes a tiny span
      // to building level. Frame the midpoint at the street zoom instead.
      await runCameraUpdate(
        map,
        CameraUpdate.newLatLngZoom(
          LatLng(
            (southwest.latitude + northeast.latitude) / 2,
            (southwest.longitude + northeast.longitude) / 2,
          ),
          routeFitMaxZoom,
        ),
      );
      return;
    }
    await runCameraUpdate(
      map,
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: southwest, northeast: northeast),
        padding,
      ),
    );
  }

  /// Whether `newLatLngBounds(bounds, padding)` on a phone-sized map (the
  /// viewport is not known here) would land past [routeFitMaxZoom] for
  /// [southwest]..[northeast]: the flat fit of the same bounds on a
  /// 390 × 700 logical-pixel map.
  static bool boundsFitPastStreetZoom(
    LatLng southwest,
    LatLng northeast, {
    double padding = 0,
  }) {
    final flat = tiltedFitCamera(
      southwest: southwest,
      northeast: northeast,
      width: 390,
      height: 700,
      padding: padding,
      maxZoom: 30,
      tilted: false,
    );
    return flat != null && flat.zoom > routeFitMaxZoom;
  }

  @override
  void upsertMarker(String id, GeoPoint point, {double heading = 0}) {
    markers.upsert(id, point, heading: heading);
  }

  @override
  void removeMarker(String id) => markers.remove(id);

  @override
  void drawRoute(String id, List<GeoPoint> points) => routes[id] = points;

  @override
  void clearRoute(String id) => routes.remove(id);

  @override
  void dispose() {
    // Never dispose plugin controllers. Drop ownership only.
    _owners.clear();
    _notifyOwner();
  }
}

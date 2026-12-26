import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformViewCreatedCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

/// A maps platform that creates its view at once, so `onMapCreated` fires
/// and the widget holds a controller with a map id, as it does in the
/// browser. Nothing else is simulated.
class FakeMapsPlatform extends GoogleMapsFlutterPlatform {
  FakeMapsPlatform({this.createsView = true});

  /// False: the view never comes up (a browser without the Maps script),
  /// so the widget never gets a controller.
  final bool createsView;
  final List<int> disposed = <int>[];
  final Set<int> _created = <int>{};

  /// The creation ids of every view built so far, in order (one per new
  /// platform map).
  List<int> get createdIds => List<int>.unmodifiable(_created);

  /// The configuration of the last view built (traffic layer, gestures…).
  MapConfiguration? lastConfiguration;
  final StreamController<MapEvent<Object?>> _events =
      StreamController<MapEvent<Object?>>.broadcast();

  /// Sends [event] as the plugin would (a camera report, for example).
  void emit(MapEvent<Object?> event) => _events.add(event);

  Stream<T> _of<T extends MapEvent<Object?>>(int mapId) =>
      _events.stream.where((e) => e is T && e.mapId == mapId).cast<T>();

  @override
  Future<void> init(int mapId) async {}

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    lastConfiguration = mapConfiguration;
    if (!_created.contains(creationId)) {
      paddingOf[creationId] = mapConfiguration.padding ?? EdgeInsets.zero;
    }
    // A view is created once, however often its widget rebuilds.
    if (createsView && _created.add(creationId)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => onPlatformViewCreated(creationId),
      );
    }
    return const SizedBox.expand();
  }

  @override
  void dispose({required int mapId}) => disposed.add(mapId);

  @override
  Future<void> updateMapConfiguration(
    MapConfiguration update, {
    required int mapId,
  }) async {
    final padding = update.padding;
    if (padding != null) paddingOf[mapId] = padding;
  }

  /// The padding each map was last told (it draws its logo in the bottom
  /// left corner of the padded map).
  final Map<int, EdgeInsets> paddingOf = <int, EdgeInsets>{};

  @override
  Future<void> updateMarkers(
    MarkerUpdates markerUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updatePolygons(
    PolygonUpdates polygonUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updatePolylines(
    PolylineUpdates polylineUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updateCircles(
    CircleUpdates circleUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updateTileOverlays({
    required Set<TileOverlay> newTileOverlays,
    required int mapId,
  }) async {}

  @override
  Future<void> updateClusterManagers(
    ClusterManagerUpdates clusterManagerUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updateHeatmaps(
    HeatmapUpdates heatmapUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates groundOverlayUpdates, {
    required int mapId,
  }) async {}

  @override
  Future<String?> getStyleError({required int mapId}) async => null;

  /// Every camera command sent to a view, in order (fixture only).
  final List<({int mapId, CameraUpdate update})> cameraUpdates =
      <({int mapId, CameraUpdate update})>[];

  @override
  Future<void> animateCamera(
    CameraUpdate cameraUpdate, {
    required int mapId,
  }) async => cameraUpdates.add((mapId: mapId, update: cameraUpdate));

  @override
  Future<void> moveCamera(
    CameraUpdate cameraUpdate, {
    required int mapId,
  }) async => cameraUpdates.add((mapId: mapId, update: cameraUpdate));

  @override
  Future<void> setMapStyle(String? mapStyle, {required int mapId}) async {}

  @override
  Future<double> getZoomLevel({required int mapId}) async => 14;

  @override
  Stream<CameraMoveStartedEvent> onCameraMoveStarted({required int mapId}) =>
      _of(mapId);
  @override
  Stream<CameraMoveEvent> onCameraMove({required int mapId}) => _of(mapId);
  @override
  Stream<CameraIdleEvent> onCameraIdle({required int mapId}) => _of(mapId);
  @override
  Stream<MarkerTapEvent> onMarkerTap({required int mapId}) => _of(mapId);
  @override
  Stream<InfoWindowTapEvent> onInfoWindowTap({required int mapId}) =>
      _of(mapId);
  @override
  Stream<MarkerDragStartEvent> onMarkerDragStart({required int mapId}) =>
      _of(mapId);
  @override
  Stream<MarkerDragEvent> onMarkerDrag({required int mapId}) => _of(mapId);
  @override
  Stream<MarkerDragEndEvent> onMarkerDragEnd({required int mapId}) =>
      _of(mapId);
  @override
  Stream<PolylineTapEvent> onPolylineTap({required int mapId}) => _of(mapId);
  @override
  Stream<PolygonTapEvent> onPolygonTap({required int mapId}) => _of(mapId);
  @override
  Stream<CircleTapEvent> onCircleTap({required int mapId}) => _of(mapId);
  @override
  Stream<MapTapEvent> onTap({required int mapId}) => _of(mapId);
  @override
  Stream<MapLongPressEvent> onLongPress({required int mapId}) => _of(mapId);
  @override
  Stream<ClusterTapEvent> onClusterTap({required int mapId}) => _of(mapId);
  @override
  Stream<GroundOverlayTapEvent> onGroundOverlayTap({required int mapId}) =>
      _of(mapId);
}

/// A finger drags the map, and the map tells its camera [to], as on a phone.
Future<void> fingerMovesMap(
  WidgetTester tester,
  FakeMapsPlatform maps,
  CameraPosition to, {
  Offset at = const Offset(200, 200),
}) async {
  final finger = await tester.startGesture(at);
  await finger.moveBy(const Offset(0, 40));
  maps.emit(CameraMoveEvent(maps.createdIds.last, to));
  await tester.pump();
  await tester.pump();
  await finger.up();
  await tester.pump();
}

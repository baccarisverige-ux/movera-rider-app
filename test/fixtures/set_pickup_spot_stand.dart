import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformViewCreatedCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_spot.dart';
import 'package:movera_rider/features/pickup/domain/pickup_walk.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';

import 'fake_maps_platform.dart';

/// Klockarvägen 37, and the same point some metres away.
const pickupHome = LatLng(59.1955, 17.6253);
LatLng metresFrom(LatLng at, {double north = 0, double east = 0}) =>
    pickupSpotOffset(at, northM: north, eastM: east);

class MemoryPickups implements PreviousPickupsStore {
  MemoryPickups([this.items = const []]);
  List<PreviousPickup> items;

  @override
  Future<List<PreviousPickup>> read() async => items;

  @override
  Future<void> write(List<PreviousPickup> pickups) async => items = pickups;
}

PreviousPickup usedAt(
  LatLng at, [
  String address = 'Klockarvägen 37, 151 38 Södertälje, Sweden',
]) => PreviousPickup(position: at, address: address, savedAt: DateTime(2026));

class StreetGeocoder extends AppGeocoding {
  StreetGeocoder({this.street = 'Klockarvägen 47, 151 38 Södertälje, Sweden'});

  String? street;
  PlaceResult? found;
  int reverseCalls = 0;
  Completer<void>? wait;

  @override
  Future<String?> reverseGeocodeAddress(double lat, double lng) async {
    reverseCalls++;
    await wait?.future;
    return street;
  }

  @override
  Future<PlaceResult?> geocodeAddress(String address) async => found;
}

class FakeWalk implements PickupWalk {
  FakeWalk({
    this.settings = const PickupWalkSettings(on: true, maxMeters: 1000),
    this.minutes = 2,
  });

  PickupWalkSettings settings;
  int minutes;
  bool fails = false;
  Completer<void>? wait;
  final asked = <({LatLng from, LatLng to})>[];

  @override
  Future<PickupWalkSettings> settingsAt(LatLng pickup) async => settings;

  @override
  Future<PickupWalkRoute?> route({
    required LatLng from,
    required LatLng to,
  }) async {
    asked.add((from: from, to: to));
    await wait?.future;
    if (fails) throw StateError('no answer');
    LatLng part(double north, double east) => LatLng(
      from.latitude + (to.latitude - from.latitude) * north,
      from.longitude + (to.longitude - from.longitude) * east,
    );
    return PickupWalkRoute(
      points: [
        from,
        part(.45, .08),
        part(.49, .14),
        part(.42, .6),
        part(.48, .74),
        part(.68, .8),
        to,
      ],
      minutes: minutes,
    );
  }
}

/// The phone's own position, with the permission already given.
class HereGeolocator extends GeolocatorPlatform {
  HereGeolocator(this.at, {this.permission = LocationPermission.whileInUse});

  LatLng at;
  LocationPermission permission;
  int prompts = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    prompts++;
    return permission;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: at.latitude,
    longitude: at.longitude,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

/// A drawn map in place of Google's: streets, the circle, the way to walk,
/// the blue dot and the logo in the corner of the padded map.
class DrawnMap extends StatelessWidget {
  const DrawnMap(this.map, {super.key, this.camera, this.dot});

  final CustomGoogleMap map;
  final CameraPosition? camera;
  final LatLng? dot;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _MapPainter(
      camera ?? map.initialPosition!,
      map.livePadding?.value ?? map.padding,
      map.polylines ?? const {},
      map.circles ?? const {},
      dot,
      map.mapType == MapType.hybrid,
      map.livePadding,
    ),
  );
}

/// The same drawing behind the real map widget: it has a controller, is told
/// its padding, and moves its camera when asked to (at once).
class DrawingMaps extends FakeMapsPlatform {
  final ValueNotifier<int> _told = ValueNotifier(0);
  final Map<int, CameraPosition> _cameras = {};

  /// The rider's finger moved the map.
  void show(CameraPosition to) {
    for (final id in _cameras.keys) {
      if (!disposed.contains(id)) _cameras[id] = to;
    }
    _told.value++;
  }

  /// The camera of the map that is still there (an airport screen has a map
  /// of its own, gone when it closes).
  CameraPosition? get camera {
    for (final MapEntry(:key, :value) in _cameras.entries) {
      if (!disposed.contains(key)) return value;
    }
    return null;
  }

  LatLng? dot;

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    super.buildViewWithConfiguration(
      creationId,
      onPlatformViewCreated,
      widgetConfiguration: widgetConfiguration,
      mapConfiguration: mapConfiguration,
      mapObjects: mapObjects,
    );
    _cameras[creationId] ??= widgetConfiguration.initialCameraPosition;
    return AnimatedBuilder(
      animation: _told,
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: _MapPainter(
          _cameras[creationId]!,
          paddingOf[creationId] ?? EdgeInsets.zero,
          mapObjects.polylines,
          mapObjects.circles,
          dot,
          mapConfiguration.mapType == MapType.hybrid,
          null,
        ),
      ),
    );
  }

  @override
  Future<void> updateMapConfiguration(
    MapConfiguration update, {
    required int mapId,
  }) async {
    await super.updateMapConfiguration(update, mapId: mapId);
    _told.value++;
  }

  @override
  Future<void> animateCamera(
    CameraUpdate cameraUpdate, {
    required int mapId,
  }) async {
    await super.animateCamera(cameraUpdate, mapId: mapId);
    final now = _cameras[mapId]!;
    _cameras[mapId] = switch (cameraUpdate) {
      CameraUpdateNewLatLngZoom(:final latLng, :final zoom) => CameraPosition(
        target: latLng,
        zoom: zoom,
      ),
      CameraUpdateNewLatLng(:final latLng) => CameraPosition(
        target: latLng,
        zoom: now.zoom,
      ),
      CameraUpdateZoomBy(:final amount) => CameraPosition(
        target: now.target,
        zoom: now.zoom + amount,
      ),
      _ => now,
    };
    _told.value++;
    // As a phone's map reports it.
    emit(CameraMoveStartedEvent(mapId));
    emit(CameraMoveEvent(mapId, _cameras[mapId]!));
    emit(CameraIdleEvent(mapId));
  }

  @override
  Future<double> getZoomLevel({required int mapId}) async =>
      _cameras[mapId]!.zoom;

  /// Where [p] stands on a screen of [screen]; the map's lower edge is the
  /// screen's, its box may begin above it.
  Offset placeOf(LatLng p, Size screen) {
    final box = LogoOverSheet.roomAbove(screen.height, screen.height * .72);
    final perPoint =
        156543.03392 *
        math.cos(camera!.target.latitude * math.pi / 180) /
        math.pow(2, camera!.zoom);
    final north = (p.latitude - camera!.target.latitude) * 111320;
    final east =
        (p.longitude - camera!.target.longitude) *
        111320 *
        math.cos(camera!.target.latitude * math.pi / 180);
    return Offset(
      screen.width / 2 + east / perPoint,
      (screen.height + box) / 2 - box - north / perPoint,
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(
    this.camera,
    this.padding,
    this.lines,
    this.circles,
    this.dot,
    this.satellite,
    this.live,
  ) : super(repaint: live);

  final CameraPosition camera;
  final EdgeInsets padding;
  final Set<Polyline> lines;
  final Set<Circle> circles;
  final LatLng? dot;
  final bool satellite;
  final ValueListenable<EdgeInsets>? live;

  @override
  void paint(Canvas canvas, Size size) {
    final pad = live?.value ?? padding;
    final perPoint =
        156543.03392 *
        math.cos(camera.target.latitude * math.pi / 180) /
        math.pow(2, camera.zoom);
    Offset at(LatLng p) => Offset(
      size.width / 2 +
          (p.longitude - camera.target.longitude) *
              111320 *
              math.cos(camera.target.latitude * math.pi / 180) /
              perPoint,
      (pad.top + size.height - pad.bottom) / 2 -
          (p.latitude - camera.target.latitude) * 111320 / perPoint,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = satellite ? const Color(0xFF4C5A45) : const Color(0xFFF1F2F0),
    );
    for (var street = -50; street <= 50; street++) {
      final paint = Paint()
        ..color = const Color(0xFFD9DCE1)
        ..strokeWidth = 14 / perPoint;
      final a = metresFrom(pickupHome, north: street * 130.0, east: -7000);
      final b = metresFrom(pickupHome, north: street * 130.0 + 300, east: 7000);
      final c = metresFrom(pickupHome, north: -7000, east: street * 110.0);
      final d = metresFrom(pickupHome, north: 7000, east: street * 110.0 - 200);
      canvas
        ..drawLine(at(a), at(b), paint)
        ..drawLine(at(c), at(d), paint);
    }
    for (final circle in circles) {
      canvas
        ..drawCircle(
          at(circle.center),
          circle.radius / perPoint,
          Paint()..color = circle.fillColor,
        )
        ..drawCircle(
          at(circle.center),
          circle.radius / perPoint,
          Paint()
            ..color = circle.strokeColor
            ..style = PaintingStyle.stroke,
        );
    }
    for (final line
        in lines.toList()..sort((a, b) => a.zIndex.compareTo(b.zIndex))) {
      canvas.drawPoints(
        ui.PointMode.polygon,
        [for (final p in line.points) at(p)],
        Paint()
          ..color = line.color
          ..strokeWidth = line.width.toDouble(),
      );
    }
    if (dot case final here?) {
      canvas
        ..drawCircle(at(here), 22, Paint()..color = const Color(0x2E4285F4))
        ..drawCircle(at(here), 10, Paint()..color = Colors.white)
        ..drawCircle(at(here), 7, Paint()..color = const Color(0xFF3B7DF0));
    }
    final logo = TextPainter(
      text: const TextSpan(
        text: 'Google',
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
          fontSize: 17,
          color: Color(0xFF66686C),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // On the owner's iPhone: 5 from the padding, 6 over it.
    logo.paint(canvas, Offset(pad.left + 5, size.height - pad.bottom - 27));
    logo.dispose();
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => true;
}

/// Notes every call that reaches the map.
class CountingMaps extends DrawingMaps {
  final List<String> calls = <String>[];
  double? firstZoom;

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    calls.add('build');
    firstZoom ??= widgetConfiguration.initialCameraPosition.zoom;
    return super.buildViewWithConfiguration(
      creationId,
      onPlatformViewCreated,
      widgetConfiguration: widgetConfiguration,
      mapConfiguration: mapConfiguration,
      mapObjects: mapObjects,
    );
  }

  @override
  Future<void> updateMapConfiguration(
    MapConfiguration update, {
    required int mapId,
  }) {
    calls.add('configuration');
    return super.updateMapConfiguration(update, mapId: mapId);
  }

  @override
  Future<void> updatePolylines(
    PolylineUpdates polylineUpdates, {
    required int mapId,
  }) async => calls.add('polylines');

  @override
  Future<void> updateCircles(
    CircleUpdates circleUpdates, {
    required int mapId,
  }) async => calls.add('circles');

  @override
  Future<void> updateMarkers(
    MarkerUpdates markerUpdates, {
    required int mapId,
  }) async => calls.add('markers');

  @override
  Future<void> animateCamera(CameraUpdate cameraUpdate, {required int mapId}) {
    calls.add('camera');
    return super.animateCamera(cameraUpdate, mapId: mapId);
  }

  @override
  Future<void> moveCamera(
    CameraUpdate cameraUpdate, {
    required int mapId,
  }) async => calls.add('camera');
}

/// Set pickup on a drawn map, as the app opens it.
class SpotStand {
  SpotStand(this.tester);

  final WidgetTester tester;

  /// The real map widget on [maps] instead of the plain drawn one.
  DrawingMaps? maps;
  final geocoder = StreetGeocoder();
  final repriced = <LatLng>[];
  SetPickupFare? Function(LatLng pin)? newPrice;
  SetPickupResult? result;
  bool closed = false;
  int paymentOpened = 0;
  CameraPosition? camera;
  LatLng? dot;

  static final _noAirports = AirportRepository(get: (_) async => {'items': []});

  CustomGoogleMap get map =>
      tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));

  Future<void> open({
    Size size = const Size(402, 874),
    FakeViewPadding padding = const FakeViewPadding(top: 62, bottom: 34),
    double text = 1,
    double pixels = 1,
    Locale? locale,
    LatLng at = pickupHome,
    String address = 'Klockarvägen 37, 151 38 Södertälje, Sweden',
    List<PreviousPickup> used = const [],
    PickupWalk? walk,
    AirportRepository? airports,
    SetPickupFare fare = const SetPickupFare(
      totalKr: 231,
      quoteId: 'q1',
      lockMeters: 300,
    ),
    SetPickupPayment payment = const SetPickupPayment(
      brand: 'cash',
      name: 'Cash',
      detail: '',
    ),
    bool here = true,
    bool fallback = false,
    List<String> stops = const [],
    bool still = false,
    bool hold = false,
    String destination = 'Hovslagarvägen 5, Södertälje',
    bool entrances = false,
  }) async {
    tester.view.physicalSize = size * pixels;
    tester.view.devicePixelRatio = pixels;
    tester.view.padding = FakeViewPadding(
      top: padding.top * pixels,
      bottom: padding.bottom * pixels,
    );
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);
    CustomGoogleMap.debugStandIn = maps != null
        ? null
        : (context) => DrawnMap(
            context.widget is CustomGoogleMap
                ? context.widget as CustomGoogleMap
                : context.findAncestorWidgetOfExactType<CustomGoogleMap>()!,
            camera: camera,
            dot: dot,
          );
    addTearDown(() => CustomGoogleMap.debugStandIn = null);
    await tester.runAsync(GlobePictures.load);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(text),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await SetPickupPage.open(
                  context,
                  initialPosition: at,
                  initialAddress: address,
                  destinationAddress: destination,
                  destinationPosition: const LatLng(59.2, 17.63),
                  stops: stops,
                  ride: const SetPickupRide(
                    rideId: 'movera',
                    name: 'Movera',
                    image: 'movera',
                    seats: 4,
                    etaMin: 5,
                    tripMinutes: 12,
                    pickupMinutes: 5,
                  ),
                  fare: fare,
                  payment: payment,
                  brandMark: (_) => const Icon(Icons.credit_card_rounded),
                  onChangePayment: () async {
                    paymentOpened++;
                    return null;
                  },
                  onRequote: (pin) async {
                    repriced.add(pin);
                    return newPrice?.call(pin);
                  },
                  geocoding: geocoder,
                  airports: airports ?? _noAirports,
                  spotsController: PickupSpotsController(
                    store: MemoryPickups(used),
                    entrancesOn: (_) async => entrances,
                  ),
                  walk: walk,
                  initialIsCurrentLocation: here,
                  positionIsFallback: fallback,
                  holdOnConfirm: hold,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle();
    camera = map.initialPosition;
  }

  Future<void> settle([int frames = 12]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Drags the map so that the pin stands [north] / [east] metres further.
  Future<void> startDrag({double north = 0, double east = 0}) async {
    final to = metresFrom(camera!.target, north: north, east: east);
    map.onCameraMoveStarted!();
    camera = CameraPosition(target: to, zoom: camera!.zoom);
    maps?.show(camera!);
    map.onCameraMove!(camera!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> endDrag() async {
    map.onCameraIdle!();
    await settle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }
}

const cardHold = Money(27720, 'SEK');

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/messages/domain/chat_options.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/safety_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';
import '../rider_look/look_harness.dart';
import '../zone_config/zone_config_fakes.dart';

const hereDriver = MatchedDriver(
  id: 'd1',
  firstName: 'Example',
  rating: 5,
  tripCount: 1685,
  yearsOnMovera: 3,
  vehicleMake: 'Volvo',
  vehicleModel: 'V60',
  vehicleColor: 'White',
  plate: 'ABC 123',
);

/// The day the pictures were approved (owner 2026-12-25).
final hereApprovedDay = DateTime(2026, 12, 25);

/// The iPhone of the approved picture.
const hereIphone = (Size(402, 874), 59.0, 34.0);
const hereSmall = (Size(320, 568), 20.0, 0.0);

/// What the server sends while the driver waits: [waited] seconds of 5 free
/// minutes, the code, the terms.
Map<String, Object?> hereWaiting({int waited = 37}) {
  final arrived = DateTime.now().toUtc().subtract(Duration(seconds: waited));
  return {
    pinRequiredKey: true,
    pickupPinKey: '4821',
    pinVerifiedKey: false,
    waitingArrivedAtKey: arrived.toIso8601String(),
    waitingFreeUntilKey: arrived
        .add(const Duration(minutes: 5))
        .toIso8601String(),
    termsKey: {
      'currency': 'SEK',
      'freeWaitMin': 5,
      'waitPerMin': {'amountMinor': 500, 'currency': 'SEK'},
      'noShowAfterMin': 5,
      'noShowFee': {'amountMinor': 6500, 'currency': 'SEK'},
      'cancelRule': {'freeMin': 0, 'type': 'fixed', 'value': 5000},
      'cancelAfterArrivedIsNoShow': true,
      'maxPickupMoveMeters': 200,
    },
  };
}

class HereFeed implements RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  final signals = <RideRealtimeSignal>[];
  int _n = 0;

  void add(
    RideStatus status, {
    Map<String, Object?> payload = const {},
    MatchedDriver? driver = hereDriver,
    int? etaSeconds,
    RealtimeKind kind = RealtimeKind.tripProjection,
  }) {
    _n++;
    events.add(
      RideRealtimeEvent(
        rideId: 'here-1',
        status: status,
        sequence: _n,
        version: _n,
        kind: kind,
        driver: driver,
        etaSeconds: etaSeconds,
        latitude: status == RideStatus.driverWaiting ? 59.3294 : 59.335,
        longitude: 18.0686,
        locationAt: DateTime.now(),
        payload: payload,
      ),
    );
  }

  @override
  bool get supportsRiderSignals => true;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async => signals.add(signal);
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void researchAfterDriverCancel() {}
  @override
  void dispose() {}
}

/// The chat of the ride, with quick replies of the server.
class HereChat implements TripMessagesTransport, TripChatExtras {
  HereChat({this.replies = true, this.sheetAutoOpen = 'new_message'});

  final bool replies;
  final String sheetAutoOpen;
  final sent = <String>[];

  static const _replies = [
    ChatQuickReply(
      id: 'coming',
      text: {
        'en': "I'm coming now",
        'sv': 'Jag kommer nu',
        'fr': "J'arrive tout de suite",
      },
    ),
    ChatQuickReply(
      id: 'two_min',
      text: {
        'en': "I'll be out in 2 minutes",
        'sv': 'Jag är ute om 2 minuter',
        'fr': 'Je sors dans 2 minutes',
      },
    ),
    ChatQuickReply(
      id: 'where',
      text: {
        'en': 'Where are you parked?',
        'sv': 'Var står du parkerad?',
        'fr': 'Où êtes-vous garé ?',
      },
    ),
  ];

  @override
  Future<ChatOptions> options(String tripId) async => ChatOptions(
    quickReplies: replies ? _replies : const [],
    quickRepliesOn: replies,
    sheetAutoOpen: sheetAutoOpen,
    sound: false,
  );
  @override
  Future<List<ChatMessage>> list(String tripId) async => const [];
  @override
  Future<ChatMessage> send(
    String tripId,
    String text, {
    required String idempotencyKey,
  }) async => ChatMessage(
    text: text,
    fromRider: true,
    messageId: 'own-$text',
    sentAt: DateTime.now(),
  );
  @override
  Future<ChatMessage> sendQuickReply(
    String tripId,
    ChatQuickReply reply,
    String text, {
    required String idempotencyKey,
  }) async {
    sent.add(reply.id);
    return send(tripId, text, idempotencyKey: idempotencyKey);
  }

  @override
  Future<ChatTranslation> translate(
    String tripId,
    String messageId,
    String to, {
    bool auto = false,
  }) async => const ChatTranslationOff();
}

class _Gps extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.precise;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Future.error(TimeoutException('no place'));
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      StreamController<Position>().stream.asBroadcastStream();
}

/// The whole page of one ride.
class HereStand {
  HereStand(this.t);

  final WidgetTester t;
  final feed = HereFeed();
  HereChat chat = HereChat();

  Finder get sheet => find.byKey(const ValueKey('waiting-panel'));
  Finder get popup => find.byType(DriverArrivedSheet);
  double get top => t.getTopLeft(sheet).dy;
  double get screen => t.view.physicalSize.height;
  double get height => screen - top;

  /// How dark the map is: 0 not at all, 1 as dark as it gets.
  double get dark =>
      t
          .widget<FadeTransition>(find.byKey(const ValueKey('here-dark')))
          .opacity
          .value /
      .46;

  static void prepare() {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUpAll(loadRealFonts);
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      RideSnapshotStore.epoch = 0;
      MessagesRepository.clearAllSessions();
      // "Driver changed" of an earlier test holds back the waiting messages
      // for six real seconds: a fast machine is here before they are over.
      SafetyNotice.reset();
      L10n.use('en');
      AppScope.instance.ride
        ..rideId = null
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..restoreFromBackend(RideStatus.idle);
      for (final name in const ['', '.global']) {
        for (final part in const ['', '/events']) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                MethodChannel('xyz.luan/audioplayers$name$part'),
                (_) async => null,
              );
        }
      }
      CustomGoogleMap.debugWaitForMaps = false;
      // The pictures say "Since 2023" for [hereDriver]'s 3 years: counted
      // from the day they were approved, not from the machine's clock.
      HereDriverCard.debugNow = hereApprovedDay;
      addTearDown(() => HereDriverCard.debugNow = null);
      final old = GoogleMapsFlutterPlatform.instance;
      GoogleMapsFlutterPlatform.instance = DrawingMaps();
      addTearDown(() {
        CustomGoogleMap.debugWaitForMaps = null;
        GoogleMapsFlutterPlatform.instance = old;
      });
    });
  }

  Future<void> open({
    (Size, double, double) phone = hereIphone,
    double text = 1,
    String language = 'en',
    bool still = false,
    RideStatus status = RideStatus.driverArriving,
    Map<String, Object?> payload = const {},
    MatchedDriver? driver = hereDriver,
    RideNotes notes = const RideNotes(),
    String payment = 'Cash',
    TargetPlatform platform = TargetPlatform.iOS,
    bool share = false,
    CardRenewal? renewal,
  }) async {
    final (size, top, bottom) = phone;
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = FakeViewPadding(top: top, bottom: bottom)
      ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(t.view.reset);
    L10n.use(language);
    addTearDown(() => L10n.use('en'));
    unawaited(SafetyController.shared.load());
    await t.pump(const Duration(seconds: 1));
    AppScope.instance.ride.restoreFromBackend(status, id: 'here-1');
    if (share) _shareOn();
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(platform: platform),
          scrollBehavior: const MoveraScrollBehavior(),
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: child!,
          ),
          home: WaitingForDriver(
            pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
            destinationAddress: 'Odenplan 2, 113 22 Stockholm',
            pickupPosition: const LatLng(59.3293, 18.0686),
            destinationPosition: const LatLng(59.3326, 18.0649),
            rideType: 'Movera',
            price: 259,
            currency: 'SEK',
            paymentMethod: payment,
            rideId: 'here-1',
            driver: driver,
            notes: notes,
            realtime: feed,
            persistRideSnapshot: false,
            tripMessages: chat,
            cardRenewal: renewal,
          ),
        ),
      ),
    );
    await frames();
    feed.add(status, payload: payload, driver: driver, etaSeconds: 240);
    await frames();
    final yes = find.byKey(const ValueKey('share-location-yes'));
    if (yes.evaluate().isEmpty) return;
    await t.tap(yes);
    await frames();
  }

  void _shareOn() {
    GuestNames.instance.readTrip({'tripId': 'here-1'});
    GeolocatorPlatform.instance = _Gps();
    final saved = AppScope.instance.riderConfig;
    AppScope.instance.riderConfig = EditedZoneConfigs({
      'Z001': {
        'liveLocation': {
          'share': true,
          'adjustPickupMeters': 0,
          'sendEverySeconds': 8,
        },
      },
    });
    addTearDown(() {
      AppScope.instance.riderConfig = saved;
      GuestNames.instance.clearForTest();
    });
  }

  Future<void> frames([int n = 14]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> arrive({
    Map<String, Object?> payload = const {},
    bool closePopup = true,
  }) async {
    feed.add(RideStatus.driverWaiting, payload: payload);
    await frames();
    if (closePopup) await this.closePopup();
  }

  Future<void> closePopup() async {
    if (popup.evaluate().isEmpty) return;
    Navigator.of(t.element(popup)).pop();
    await frames();
  }

  void message(String text, {String id = 'm1'}) =>
      MessagesController.ingestStreamMessage('here-1', {
        'messageId': id,
        'tripId': 'here-1',
        'from': 'driver',
        'text': text,
        'at': DateTime.now().toUtc().toIso8601String(),
      });

  Future<void> drag(double dy, {double speed = 0}) async {
    final from = Offset(t.view.physicalSize.width / 2 - 60, top + 40);
    if (speed > 0) {
      await t.flingFrom(from, Offset(0, dy), speed);
    } else {
      final finger = await t.startGesture(from);
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(Offset(0, dy / 20));
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 200));
      await finger.moveBy(Offset.zero);
      await finger.up();
    }
    await frames(20);
  }

  Future<void> close() async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 35));
    FindingDriverController.active = null;
    AppScope.instance.promotion.value = null;
    debugDisableShadows = true;
  }

  /// [clock]: the picture shows a running time, so it is drawn and checked
  /// for errors, but not compared.
  Future<void> shot(String name, {bool clock = false}) async {
    for (final el in find.byType(Image).evaluate()) {
      await t.runAsync(() => precacheImage((el.widget as Image).image, el));
    }
    await precacheDrawings(t);
    await frames(4);
    if (!clock || autoUpdateGoldenFiles) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    }
    expect(t.takeException(), isNull);
  }
}

// #759 round 2 screenshots (real fonts): the 3 route screens, For me /
// guest sheets (mockup v8), the Choose on map bar, and the guest line on the
// ride screens next to a normal ride.
// Opt-in: `PLAN_SHOTS=<dir> POPPINS=<dir> flutter test <this>`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

final String? _dir = Platform.environment['PLAN_SHOTS'];
final String _poppins = Platform.environment['POPPINS'] ?? '';
const _here = GeoPoint(59.3326, 18.0649);

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
    ('Roboto', 'Regular'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins-$file.ttf')))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const recents = [
    'Odenplan 1, 113 22 Stockholm',
    'Arlanda Terminal 5, 190 45 Stockholm-Arlanda',
    'Gamla stan 3, 111 29 Stockholm',
  ];
  const points = {
    'Odenplan 1, 113 22 Stockholm': GeoPoint(59.3430, 18.0496),
    'Arlanda Terminal 5, 190 45 Stockholm-Arlanda': GeoPoint(59.6498, 17.9238),
  };

  Future<void> shoot(
    WidgetTester tester,
    String file,
    Widget Function() page, {
    double width = 390,
    double scale = 1,
    double keyboard = 0,
    Future<void> Function()? act,
  }) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
    await tester.runAsync(_fonts);
    tester.view.physicalSize = Size(width * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: page(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (act != null) await act();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull, reason: file);
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_dir/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Widget picker({
    String? title,
    bool saved = true,
    bool guest = false,
    String field = 'destination',
  }) => RoutePickerPage(
    pageTitle: title,
    pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
    destinationAddress: title == null ? '' : 'Slussen 1, 111 30 Stockholm',
    stops: const [],
    stopsSupported: true,
    pickupLocked: title == 'Change route',
    initialField: field,
    capture: EarlyInputCapture(),
    here: _here,
    homeAddress: saved ? 'Klockarvägen 37, 151 62 Södertälje' : null,
    workAddress: saved ? 'Sveavägen 10, 111 57 Stockholm' : null,
    savedPlaces: saved
        ? const [
            SavedPlaceData(title: 'Gym', type: 'gym', address: 'Gymvägen 1'),
            SavedPlaceData(title: 'Mamma', type: 'mamma', address: 'Mor 2'),
          ]
        : const [],
    recent: recents,
    recentPoints: points,
    guestBooking: guest ? Future.value(true) : null,
    onSetFavourite: title == null ? (_) async => null : null,
    onPickOnMap: ({required pickup, required address}) async => null,
    onFinish: (_) async => null,
  );

  setUp(() {
    GuestRiderDraft.instance.clear();
    GuestNames.instance.clearForTest();
  });

  // 1. The three route screens, nothing saved and several saved.
  for (final (name, title, field) in [
    ('plan', null, 'destination'),
    ('change-route', 'Change route', 'destination'),
    ('adjust-pickup', 'Adjust pickup', 'pickup'),
  ]) {
    for (final saved in [false, true]) {
      for (final (width, scale) in [(390.0, 1.0), (320.0, 1.3)]) {
        final file =
            'r2-$name-${saved ? 'saved' : 'nothing'}-${width.round()}-x$scale.png';
        testWidgets(file, skip: _dir == null, (tester) async {
          await shoot(
            tester,
            file,
            () => picker(
              title: title,
              saved: saved,
              guest: title == null,
              field: field,
            ),
            width: width,
            scale: scale,
          );
        });
      }
    }
  }

  testWidgets('r2-plan-typing-390.png', skip: _dir == null, (tester) async {
    await shoot(
      tester,
      'r2-plan-typing-390.png',
      () => picker(guest: true),
      keyboard: 300,
      act: () async {
        await tester.enterText(_key('route-picker-field-destination'), 'Oden');
        await tester.pump(RoutePickerPage.suggestDebounce);
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      },
    );
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.3)]) {
    final s = '${width.round()}-x$scale';
    testWidgets('r2-map-bar-keyboard-$s.png', skip: _dir == null, (t) async {
      await shoot(
        t,
        'r2-map-bar-keyboard-$s.png',
        () => picker(guest: true),
        width: width,
        scale: scale,
        keyboard: 300,
      );
    });
    testWidgets('r2-who-me-only-$s.png', skip: _dir == null, (t) async {
      await shoot(
        t,
        'r2-who-me-only-$s.png',
        () => picker(guest: true),
        width: width,
        scale: scale,
        act: () async {
          await t.tap(_key('guest-pill'));
        },
      );
    });
    testWidgets('r2-who-with-guest-$s.png', skip: _dir == null, (t) async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await shoot(
        t,
        'r2-who-with-guest-$s.png',
        () => picker(guest: true),
        width: width,
        scale: scale,
        act: () async {
          await t.tap(_key('guest-pill'));
        },
      );
    });
    for (final (name, first, last) in [
      ('empty', '', ''),
      ('typed', 'Ali', 'Omar'),
      ('invalid', 'Ali2', ''),
    ]) {
      testWidgets('r2-add-someone-$name-$s.png', skip: _dir == null, (t) async {
        await shoot(
          t,
          'r2-add-someone-$name-$s.png',
          () => picker(guest: true),
          width: width,
          scale: scale,
          act: () async {
            await t.tap(_key('guest-pill'));
            for (var i = 0; i < 10; i++) {
              await t.pump(const Duration(milliseconds: 100));
            }
            await t.tap(_key('guest-who-add'));
            for (var i = 0; i < 10; i++) {
              await t.pump(const Duration(milliseconds: 100));
            }
            if (first.isNotEmpty) {
              await t.enterText(_key('guest-first'), first);
            }
            if (last.isNotEmpty) await t.enterText(_key('guest-last'), last);
          },
        );
      });
    }
    testWidgets('r2-for-ali-pill-$s.png', skip: _dir == null, (t) async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await shoot(
        t,
        'r2-for-ali-pill-$s.png',
        () => picker(guest: true),
        width: width,
        scale: scale,
      );
    });
  }

  // After booking: the same screens, guest vs normal ride.
  for (final guest in [true, false]) {
    final tag = guest ? 'guest' : 'normal';
    testWidgets('r2-after-ride-details-$tag.png', skip: _dir == null, (
      t,
    ) async {
      if (guest) GuestNames.instance.remember('r1', 'Ali Omar');
      await shoot(
        t,
        'r2-after-ride-details-$tag.png',
        () => Scaffold(
          body: RideDetailsSheet(
            rideId: 'r1',
            pickupAddress: 'Sergels torg 1, Stockholm',
            destinationAddress: 'Arlanda Terminal 5',
            rideType: 'Movera',
            price: 522,
            paymentMethod: 'Cash',
            notes: RideNotes.empty,
            onCancelTrip: () {},
          ),
        ),
      );
    });
    testWidgets('r2-after-receipt-$tag.png', skip: _dir == null, (t) async {
      if (guest) GuestNames.instance.remember('r1', 'Ali Omar');
      await shoot(
        t,
        'r2-after-receipt-$tag.png',
        () => Scaffold(
          body: RideCompletedTripDetail(
            rideId: 'r1',
            receiptLoader: (_) async => null,
            receiptRetryDelays: const [],
            controller: RideCompleteController(
              trips: const TripReceiptRepository(
                receipt: TripReceipt(
                  pickup: 'Sergels torg 1, Stockholm',
                  destination: 'Arlanda Terminal 5',
                  total: '522 kr',
                  method: 'Cash',
                ),
              ),
            ),
          ),
        ),
      );
    });
    testWidgets('r2-after-booked-ride-$tag.png', skip: _dir == null, (t) async {
      late ReservationController c;
      await t.runAsync(() async {
        c = ReservationController(
          store: LocalReservationRepository(
            storage: MemoryReservationStorage(),
            nextId: () => 'rsv_1',
          ),
        );
        await c.create(
          ReservationDraft(
            scheduledPickupAt: DateTime.utc(2026, 12, 23, 4, 55),
            pickup: const ReservationPlace(label: 'Klockarvägen 37'),
            destination: const ReservationPlace(label: 'Arlanda Express'),
            categoryId: 'economy',
            categoryName: 'Movera',
            categoryImage: 'assets/images/rides/movera.webp',
            price: 522,
            paymentMethod: 'Cash',
            guestName: guest ? 'Ali Omar' : null,
          ),
        );
      });
      await shoot(
        t,
        'r2-after-booked-ride-$tag.png',
        () => UpcomingReservationPage(reservationId: 'rsv_1', controller: c),
      );
    });
  }
}

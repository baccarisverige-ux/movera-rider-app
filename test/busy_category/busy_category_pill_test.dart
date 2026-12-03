// v0.18.200 (contract.json#busyCategory; owner 2026-12-03 "Busy but still can
// book", "V1 grey Busy pill"): a category with no free driver shows a small
// grey pill with the busy text where the time line was; the row stays
// selectable and bookable; the selection never moves; no popup. A ride booked
// for later never shows it; an older server (no availability) = as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/config/busy_label_settings.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';

class _Quotes implements QuoteRepository {
  _Quotes(this.busy, {this.availabilitySent = true});

  /// The categories the server says are busy.
  final Set<String> busy;
  final bool availabilitySent;

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) {
    final isBusy = busy.contains(rideType);
    return Future<RideQuote>.value(
      RideQuote(
        id: 'q-$rideType',
        rideType: rideType,
        totalMinor: 25900,
        currency: 'SEK',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        signedPayload: 'sig',
        tripSeconds: 900,
        pickupEtaSeconds: isBusy ? null : 300,
        availability: !availabilitySent
            ? null
            : isBusy
            ? QuoteAvailability.busy
            : QuoteAvailability.available,
      ),
    );
  }
}

Map<String, dynamic> _wire({Object? availability, Object? pickupAt}) => {
  'quoteId': 'q1',
  'categoryId': 'economy',
  'total': {'amountMinor': 12000, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'expiresAt': '2030-01-01T00:00:00Z',
  'availability': ?availability,
  'pickupAt': ?pickupAt,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('wire', () {
    test('availability is read; unknown words and absent = null', () {
      QuoteAvailability? of(Object? a) => ApiQuoteRepository.contractQuoteOf(
        _wire(availability: a),
      )!.availability;
      expect(of('busy'), QuoteAvailability.busy);
      expect(of('available'), QuoteAvailability.available);
      expect(of('unknown'), QuoteAvailability.unknown);
      expect(of('nope'), isNull);
      expect(of(null), isNull);
    });
    test('isBusy only for a live quote marked busy', () {
      expect(
        ApiQuoteRepository.contractQuoteOf(_wire(availability: 'busy'))!.isBusy,
        isTrue,
      );
      expect(
        ApiQuoteRepository.contractQuoteOf(
          _wire(availability: 'busy', pickupAt: '2030-01-01T10:00:00Z'),
        )!.isBusy,
        isFalse,
      );
      expect(
        ApiQuoteRepository.contractQuoteOf(
          _wire(availability: 'unknown'),
        )!.isBusy,
        isFalse,
      );
    });
    test('busyLabel setting: defaults, language fallback, bad values', () {
      const d = BusyLabelSettings();
      expect(d.on, isTrue);
      expect(d.textIn('sv'), 'Upptagen');
      expect(d.textIn('fr'), 'Occupé');
      expect(d.textIn('en'), 'Busy');
      expect(d.textIn('ar'), 'Busy');
      final s = BusyLabelSettings.fromWire({
        'on': false,
        'text': {'sv': 'Full', 'en': '', 'fr': 3},
      });
      expect(s.on, isFalse);
      expect(s.textIn('sv'), 'Full');
      expect(s.textIn('en'), 'Busy');
      expect(s.textIn('fr'), 'Occupé');
      expect(BusyLabelSettings.fromWire('x').on, isTrue);
    });
  });

  Future<void> open(
    WidgetTester tester,
    RideSelectionController selection,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Stockholm Central',
          destinationAddress: 'Odenplan',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3429, 18.0496),
          pickupAlreadyConfirmed: true,
          selection: selection,
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'a busy category shows the grey Busy pill instead of its time line; '
    'the others keep "HH:MM · N min"',
    (tester) async {
      final selection = RideSelectionController(quotes: _Quotes({'xl'}));
      addTearDown(selection.dispose);
      await open(tester, selection);
      expect(find.byKey(const ValueKey('busy-pill-xl')), findsOneWidget);
      expect(find.text('Busy'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^\d\d:\d\d · \d+ min$')),
        findsWidgets,
      );
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'a busy row stays selectable; the selection never moves by itself',
    (tester) async {
      final selection = RideSelectionController(quotes: _Quotes({'comfort'}));
      addTearDown(selection.dispose);
      await open(tester, selection);
      final before = selection.selectedRideId;
      expect(before, isNot('comfort'));
      final pill = find.text('Comfort').first;
      await tester.ensureVisible(pill);
      await tester.tap(pill, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(selection.selectedRideId, 'comfort');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('the selected category turning busy keeps the selection', (
    tester,
  ) async {
    final selection = RideSelectionController(quotes: _Quotes({'economy'}));
    addTearDown(selection.dispose);
    selection.selectRide('economy', 0);
    await open(tester, selection);
    expect(find.byKey(const ValueKey('busy-pill-economy')), findsOneWidget);
    expect(selection.selectedRideId, 'economy');
  });

  testWidgets('an older server (no availability): no pill, as before', (
    tester,
  ) async {
    final selection = RideSelectionController(
      quotes: _Quotes({'xl'}, availabilitySent: false),
    );
    addTearDown(selection.dispose);
    await open(tester, selection);
    expect(find.byKey(const ValueKey('busy-pill-xl')), findsNothing);
    expect(find.text('Busy'), findsNothing);
  });

  testWidgets('a ride booked for later never shows Busy', (tester) async {
    final selection = RideSelectionController(quotes: _Quotes({'xl'}));
    addTearDown(selection.dispose);
    selection.setBookingMode(BookingMode.scheduled);
    selection.scheduleFor(DateTime(2026, 10, 13, 6, 55));
    await open(tester, selection);
    expect(find.byKey(const ValueKey('busy-pill-xl')), findsNothing);
    expect(find.text('Busy'), findsNothing);
  });
}

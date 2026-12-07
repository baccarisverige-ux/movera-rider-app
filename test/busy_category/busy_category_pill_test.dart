// v0.18.200 (contract.json#busyCategory; owner 2026-12-03 "Busy but still can
// book", "V1 grey Busy pill"): a category with no free driver shows a small
// grey pill with the busy text where the time line was; the row stays
// selectable and bookable; the selection never moves; no popup. A ride booked
// for later never shows it; an older server (no availability) = as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/eta_pill.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/busy_label_settings.dart';
import '../zone_config/zone_config_fakes.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';

class _Quotes implements QuoteRepository {
  _Quotes(
    this.busy, {
    this.availabilitySent = true,
    this.ttl = const Duration(minutes: 5),
  });

  /// The categories the server says are busy (changeable: a re-quote reads it again).
  Set<String> busy;
  final Duration ttl;
  int calls = 0;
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
    calls++;
    final isBusy = busy.contains(rideType);
    return Future<RideQuote>.value(
      RideQuote(
        id: 'q-$rideType',
        rideType: rideType,
        totalMinor: 25900,
        currency: 'SEK',
        expiresAt: DateTime.now().add(ttl),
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
    test('busyLabel setting: admin text per language, else null (l10n)', () {
      const d = BusyLabelSettings();
      expect(d.on, isTrue);
      expect(d.textIn('sv'), isNull);
      final s = BusyLabelSettings.fromWire({
        'on': false,
        'text': {'sv': 'Full', 'en': '', 'fr': 3},
      });
      expect(s.on, isFalse);
      expect(s.textIn('sv'), 'Full');
      expect(s.textIn('en'), isNull);
      expect(s.textIn('fr'), isNull);
      expect(BusyLabelSettings.fromWire('x').on, isTrue);
    });
  });

  Finder circle(String id) =>
      find.byKey(ValueKey('select-ride-no-time-spinner-$id'));
  Finder spoken(String id) =>
      find.byKey(ValueKey('select-ride-no-time-label-$id'));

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

  // RIDER-CHOOSE-RIDE-V38 (BUSY-SPINNER B, owner 2026-12-07; rewritten from
  // the Busy pill): a busy category shows a turning circle and "min",
  // spoken as the Busy text; the others keep plain "N min".
  testWidgets(
    'a busy category shows the turning circle, spoken "Busy"; the others '
    'keep "N min"',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final selection = RideSelectionController(quotes: _Quotes({'xl'}));
      addTearDown(selection.dispose);
      await open(tester, selection);
      expect(circle('xl'), findsOneWidget);
      expect(tester.getSemantics(spoken('xl')).label, contains('Busy'));
      expect(find.byKey(const ValueKey('busy-pill-xl')), findsNothing);
      expect(find.textContaining(RegExp(r'^\d+ min$')), findsWidgets);
      expect(find.byType(EtaPill), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      semantics.dispose();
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
    expect(circle('economy'), findsWidgets);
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

  group('zone busyLabel (Fable)', () {
    late RiderConfigRepository saved;
    setUp(() => saved = AppScope.instance.riderConfig);
    tearDown(() => AppScope.instance.riderConfig = saved);

    testWidgets('busyLabel.on false: no pill, the row looks as before', (
      tester,
    ) async {
      AppScope.instance.riderConfig = EditedZoneConfigs({
        'Z001': {
          'busyLabel': {'on': false},
        },
      });
      final selection = RideSelectionController(quotes: _Quotes({'comfort'}));
      addTearDown(selection.dispose);
      await open(tester, selection);
      expect(find.byKey(const ValueKey('busy-pill-comfort')), findsNothing);
      expect(find.text('Busy'), findsNothing);
    });

    testWidgets('the admin text wins over the app translation', (tester) async {
      AppScope.instance.riderConfig = EditedZoneConfigs({
        'Z001': {
          'busyLabel': {
            'on': true,
            'text': {'en': 'All taken', 'sv': 'Fullt', 'fr': 'Complet'},
          },
        },
      });
      final semantics = tester.ensureSemantics();
      final selection = RideSelectionController(quotes: _Quotes({'comfort'}));
      addTearDown(selection.dispose);
      await open(tester, selection);
      expect(circle('comfort'), findsOneWidget);
      final said = tester.getSemantics(spoken('comfort')).label;
      expect(said, contains('All taken'));
      expect(said, isNot(contains('Busy')));
      semantics.dispose();
    });
  });

  testWidgets(
    'turning busy: available -> busy on the re-quote, the selection stays',
    (tester) async {
      final quotes = _Quotes(<String>{}, ttl: const Duration(seconds: 2));
      final selection = RideSelectionController(quotes: quotes);
      addTearDown(selection.dispose);
      selection.selectRide('comfort', 0);
      await open(tester, selection);
      expect(find.byKey(const ValueKey('busy-pill-comfort')), findsNothing);
      final first = quotes.calls;
      quotes.busy = {'comfort'};
      for (var i = 0; i < 40 && quotes.calls == first; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(quotes.calls, greaterThan(first), reason: 're-quoted');
      expect(circle('comfort'), findsWidgets);
      expect(selection.selectedRideId, 'comfort');
      expect(find.byType(SnackBar), findsNothing);
    },
  );
}

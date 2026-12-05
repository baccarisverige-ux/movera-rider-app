import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';

/// Rider job 7 idea 1 (Fable option b): a read-only "being priced now"
/// signal per ride, so the tile can fade an old price into the shimmer
/// while a new round runs. It changes no price, selection or booking.
class _Gated implements QuoteRepository {
  final Map<String, Completer<RideQuote>> pending = {};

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
    final c = Completer<RideQuote>();
    pending[rideType] = c;
    return c.future;
  }

  void answer(String id, int minor) => pending
      .remove(id)!
      .complete(
        RideQuote(
          id: 'q_$id',
          rideType: id,
          totalMinor: minor,
          currency: 'SEK',
          expiresAt: DateTime.now().add(const Duration(minutes: 2)),
          signedPayload: 'mock-api',
        ),
      );

  void refuse(String id) => pending
      .remove(id)!
      .completeError(
        const ApiError(
          code: 'invalid_request',
          message: 'No.',
          statusCode: 400,
        ),
      );
}

void main() {
  late _Gated quotes;
  late RideSelectionController selection;
  late List<String> ids;

  setUp(() {
    quotes = _Gated();
    selection = RideSelectionController(
      store: RideSelectionRepository(),
      quotes: quotes,
    );
    ids = selection.rides().map((r) => r.id).toList();
  });

  Future<void> start({Duration timeout = const Duration(seconds: 30)}) async {
    unawaited(
      selection.loadQuotes(
        generation: selection.beginQuotes(),
        pickup: 'A',
        destination: 'B',
        parallelism: 99,
        timeout: timeout,
      ),
    );
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('true from round start, false as each quote lands', () async {
    expect(ids, isNotEmpty);
    expect(ids.any(selection.isQuoting), isFalse);
    await start();
    expect(ids.every(selection.isQuoting), isTrue);
    quotes.answer(ids.first, 12300);
    await settle();
    expect(selection.isQuoting(ids.first), isFalse);
    expect(ids.skip(1).every(selection.isQuoting), isTrue);
    for (final id in ids.skip(1)) {
      quotes.answer(id, 20000);
    }
    await settle();
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('false after a failure', () async {
    await start();
    for (final id in ids) {
      quotes.refuse(id);
    }
    await settle();
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('false after a timeout', () async {
    await start(timeout: const Duration(milliseconds: 20));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('false after cancel', () async {
    await start();
    selection.cancelPendingQuotes();
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('a superseding round owns the signal', () async {
    await start();
    final first = Map.of(quotes.pending);
    await start();
    // The old round's answers end nothing of the new round.
    for (final c in first.values) {
      if (!c.isCompleted) c.completeError(StateError('old'));
    }
    await settle();
    expect(ids.every(selection.isQuoting), isTrue);
    selection.cancelPendingQuotes();
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('false after dispose', () async {
    await start();
    selection.dispose();
    expect(ids.any(selection.isQuoting), isFalse);
  });

  test('a ride not in the round is never quoting', () async {
    await start();
    expect(selection.isQuoting('no-such-ride'), isFalse);
  });

  test('the price getters behave as before', () async {
    await start();
    final id = ids.first;
    expect(selection.authoritativePriceFor(id), isNull);
    quotes.answer(id, 12300);
    await settle();
    expect(selection.authoritativePriceFor(id), 123);
    expect(selection.priceFor(id, 999), 123);
    // A new round keeps the held price until it is replaced.
    await start();
    expect(selection.isQuoting(id), isTrue);
    expect(selection.authoritativePriceFor(id), 123);
    expect(selection.priceFor(id, 999), 123);
  });
}

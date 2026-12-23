part of 'finding_driver_controller.dart';

/// v0.18.186 (contract.json#upgradeWhileSearching; owner 2026-11-29
/// "Everything now"): the server's upgrade price while searching and the
/// switch. Only the server decides what is offered and what it costs.
sealed class UpgradeConfirmResult {
  const UpgradeConfirmResult();
}

class UpgradeConfirmed extends UpgradeConfirmResult {
  const UpgradeConfirmed();
}

/// The price ran out: [fresh] is the new price to show (null: none).
class UpgradeExpired extends UpgradeConfirmResult {
  const UpgradeExpired(this.fresh);
  final Map<String, dynamic>? fresh;
}

/// A driver accepted first; the ride keeps its category and price.
class UpgradeTooLate extends UpgradeConfirmResult {
  const UpgradeTooLate();
}

class UpgradeFailed extends UpgradeConfirmResult {
  const UpgradeFailed();
}

extension FindingDriverUpgrade on FindingDriverController {
  /// POST /trips/{tripId}/upgrade-quote. Null when nothing is offered now;
  /// [retryAfter] gets the server's wait when the offer starts later.
  Future<Map<String, dynamic>?> fetchUpgradeQuote({
    void Function(Duration wait)? retryAfter,
    bool cancelSheet = false,
  }) async {
    final id = ownedRideId ?? ride.rideId;
    if (id == null || id.isEmpty || !api.contractWire) return null;
    try {
      return await api.post(
        '/api/v1/trips/${Uri.encodeComponent(id)}/upgrade-quote',
        // v0.18.191: from the cancel sheet the offer is there at any time.
        body: cancelSheet
            ? const <String, dynamic>{'context': 'cancel_sheet'}
            : const <String, dynamic>{},
        idempotencyKey: newIdempotencyKey('upgrade-quote'),
      );
    } on ApiError catch (error) {
      if (error.reason == 'upgrade_not_yet') {
        retryAfter?.call(error.retryAfter ?? const Duration(seconds: 30));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// POST /trips/{tripId}/upgrade with the trip version the rider last saw.
  Future<UpgradeConfirmResult> confirmUpgrade(String upgradeQuoteId) async {
    final id = ownedRideId ?? ride.rideId;
    if (id == null || id.isEmpty) return const UpgradeFailed();
    try {
      final (key, body) = _upgradeSends[upgradeQuoteId] ??= (
        newIdempotencyKey('upgrade'),
        {
          'upgradeQuoteId': upgradeQuoteId,
          'expectedVersion': ?ride.projectionVersionOf(id),
        },
      );
      final response = await api.post(
        '/api/v1/trips/${Uri.encodeComponent(id)}/upgrade',
        body: body,
        idempotencyKey: key,
      );
      _upgradeSends.remove(upgradeQuoteId);
      ride.observeProjection(response);
      await _adoptUpgradedPrice(id, response);
      return const UpgradeConfirmed();
    } on ApiError catch (error) {
      // A real answer (4xx) ends the request: the next tap is a new one
      // with the version the app sees then. Only a lost answer (no status,
      // or 5xx) keeps it, to be sent again unchanged.
      final status = error.statusCode;
      if (status != null && status < 500) {
        _upgradeSends.remove(upgradeQuoteId);
      }
      if (error.reason == 'upgrade_quote_expired') {
        return UpgradeExpired(await fetchUpgradeQuote());
      }
      if (error.reason == 'driver_already_accepted') {
        return const UpgradeTooLate();
      }
      return const UpgradeFailed();
    } catch (_) {
      return const UpgradeFailed();
    }
  }

  /// PROMOTIONS price (0.18.213): a trip that showed a Movera discount
  /// takes the upgraded fare of the answer with the fresh trip's own
  /// discount line at once (none when the upgrade dropped the line: the
  /// full fare is then shown until boarding applies it again). A trip
  /// without a discount is left as before.
  Future<void> _adoptUpgradedPrice(
    String id,
    Map<String, dynamic> response,
  ) async {
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.moveraDiscountMinor <= 0) return;
    final trip = tripProjectionOf(response);
    final fare = Money.fromWire(trip?['fare']);
    if (trip == null || fare == null || fare.currency != currency) return;
    final discountMinor = await TripDiscountRefresh.after(
      lastMinor: snapshot.moveraDiscountMinor,
      tripId: id,
      currency: currency,
      fareMajor: fare.major,
      answer: trip,
      api: api,
    );
    final current = _snapshot;
    if (current == null || _disposed) return;
    final updated = current.copyWith(
      price: fare.major,
      moveraDiscountMinor: discountMinor,
      savedAt: DateTime.now(),
    );
    _snapshot = updated;
    await _store.save(updated);
    _onTick?.call(elapsedSeconds);
  }
}

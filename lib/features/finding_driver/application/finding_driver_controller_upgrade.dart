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
      final response = await api.post(
        '/api/v1/trips/${Uri.encodeComponent(id)}/upgrade',
        body: {
          'upgradeQuoteId': upgradeQuoteId,
          'expectedVersion': ?ride.projectionVersionOf(id),
        },
        idempotencyKey: newIdempotencyKey('upgrade'),
      );
      ride.observeProjection(response);
      return const UpgradeConfirmed();
    } on ApiError catch (error) {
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
}

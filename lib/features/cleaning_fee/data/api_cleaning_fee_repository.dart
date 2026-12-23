import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

/// The rider's cleaning claims on the server (contract 0.18.259, frozen
/// 5e7fd96a, copied in contracts/).
class ApiCleaningFeeRepository implements CleaningFeeRepository {
  ApiCleaningFeeRepository({
    required ApiClient api,
    CardActionConfirmer? confirmer,
  }) : _api = api,
       _confirmer = confirmer;

  final ApiClient _api;
  final CardActionConfirmer? _confirmer;

  static const path = '/api/v1/rider/cleaning-claims';

  /// GET /rider/cleaning-claims?cursor&limit → CleaningClaimList { items,
  /// nextCursor? }: every page, to the last (at most [maxPages]).
  @override
  Future<List<CleaningFeeClaim>> claims() async {
    final all = <CleaningFeeClaim>[];
    String? cursor;
    for (var page = 0; page < maxPages; page++) {
      final body = await _api.get(
        cursor == null
            ? '$path?limit=$pageSize'
            : '$path?limit=$pageSize&cursor=${Uri.encodeQueryComponent(cursor)}',
      );
      final items = body['items'];
      if (items is List) {
        for (final j in items) {
          if (CleaningFeeClaim.fromWire(j) case final c?) all.add(c);
        }
      }
      final next = body['nextCursor'];
      if (next is! String || next.isEmpty || next == cursor) break;
      cursor = next;
    }
    return all;
  }

  static const pageSize = 50;

  /// A guard against a server that never ends the list.
  static const maxPages = 20;

  /// (1) A photo url is an origin-relative path starting /api/v1/ (as
  /// TripProjection.driver.photoUrl): read at the server origin with the
  /// rider's sign-in ([ApiClient.getBytes]); 404 = null. Any other url is
  /// never asked, so the sign-in never leaves our server.
  @override
  Future<List<int>?> photoBytes(String url) async {
    if (!url.startsWith('/api/v1/') || url.contains('..')) return null;
    return _api.getBytes(url);
  }

  /// (5) Pay with the trip's card, else the default card. 402
  /// payment_action_required is the booking's shape: the bank's check opens
  /// once (the secret from GET /rider/cards/intents/{id}, purpose
  /// cleaning_fee) and .../pay goes again with a NEW Idempotency-Key; the
  /// server reuses its waiting intent, never a second charge. A lost answer
  /// is [CleaningFeePayResult.noAnswer]; the next Pay keeps its key.
  /// The Idempotency-Key of a Pay whose answer was lost, per claim: the
  /// next Pay sends the same one, so the server answers the first Pay again
  /// and never charges twice. Dropped on any real answer.
  final Map<String, String> _lostPayKeys = {};

  @override
  Future<CleaningFeePayResult> pay(String claimId) async {
    final pay = '$path/${Uri.encodeComponent(claimId)}/pay';
    final key = _lostPayKeys[claimId] ?? newIdempotencyKey('cleaning_fee_pay');
    final CleaningFeePayResult result;
    try {
      final sent =
          await CardCheckedSend(
            _confirmer ?? StripeCardActionConfirmer(api: _api),
          ).send(
            () => _api.post(pay, idempotencyKey: key),
            // After the bank's check: a NEW key (the server reuses its intent).
            repeat: (_) => _api.post(
              pay,
              idempotencyKey: newIdempotencyKey('cleaning_fee_pay'),
            ),
          );
      result = switch (sent) {
        CardSendDone() => CleaningFeePayResult.paid,
        CardSendRefused() => CleaningFeePayResult.declined,
        CardSendClosed() ||
        CardSendCouldNotStart() => CleaningFeePayResult.actionRequired,
        CardSendBlocked() => CleaningFeePayResult.failed,
      };
    } on ApiError catch (e) {
      final status = e.statusCode;
      if (status == null || status >= 500) {
        _lostPayKeys[claimId] = key;
        return CleaningFeePayResult.noAnswer;
      }
      _lostPayKeys.remove(claimId);
      return CleaningFeePayResult.ofRefusal(status, e.reason);
    } catch (_) {
      // No connection: the answer is lost, the charge may have gone.
      _lostPayKeys[claimId] = key;
      return CleaningFeePayResult.noAnswer;
    }
    _lostPayKeys.remove(claimId);
    return result;
  }

  @override
  Future<bool> disagree(String claimId, {String? words}) async {
    try {
      await _api.post(
        '$path/${Uri.encodeComponent(claimId)}/disagree',
        body: {'words': ?words},
        idempotencyKey: newIdempotencyKey('cleaning_fee_disagree'),
      );
      return true;
    } on ApiError {
      return false;
    }
  }
}

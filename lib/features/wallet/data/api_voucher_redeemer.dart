import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';

/// Owner 2026-12-09, promotions server route: a voucher code redeemed into
/// the rider's wallet.
///
/// `POST /api/v1/rider/vouchers/redeem` (rider token, Idempotency-Key)
/// `{code}` -> 200 `{voucherId, code, credited: Money, balance: Money,
/// redeemedAt, alreadyRedeemed}`; 400 `voucher_invalid`, 409 `voucher_used`
/// or `voucher_expired`.
class ApiVoucherRedeemer implements VoucherRedeemer {
  ApiVoucherRedeemer({required ApiClient api}) : _api = api;

  static const path = '/api/v1/rider/vouchers/redeem';

  final ApiClient _api;

  /// One key per code, so a retry after a lost answer is the same redeem.
  final Map<String, String> _keys = {};

  @override
  Future<VoucherOutcome> redeem(String code, {required String currency}) async {
    final normalized = code.trim().toUpperCase();
    if (!voucherCodeShape.hasMatch(normalized)) return const VoucherInvalid();
    final key = _keys.putIfAbsent(
      normalized,
      () => newIdempotencyKey('voucher'),
    );
    final Map<String, dynamic> json;
    try {
      json = await _api.post(
        path,
        body: {'code': normalized},
        idempotencyKey: key,
      );
    } on ApiError catch (error) {
      return switch (error.reason ?? error.code) {
        'voucher_invalid' => const VoucherInvalid(),
        'voucher_used' => const VoucherUsed(),
        'voucher_expired' => const VoucherExpired(),
        _ => const VoucherFailed(),
      };
    } catch (_) {
      return const VoucherFailed();
    }
    final credited = Money.fromWire(json['credited']);
    if (credited == null) return const VoucherFailed();
    return VoucherCredited(
      credited,
      balance: Money.fromWire(json['balance']),
      alreadyRedeemed: json['alreadyRedeemed'] == true,
    );
  }
}

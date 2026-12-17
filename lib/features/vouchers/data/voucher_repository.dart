import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';

/// The answer of `POST /rider/vouchers/redeem` (contract.json#promotions
/// .vouchers.redeem). [alreadyRedeemed]: this rider had redeemed the code
/// before; nothing was credited now.
class VoucherRedeemed {
  const VoucherRedeemed({
    required this.credited,
    required this.balance,
    required this.alreadyRedeemed,
  });

  final Money credited;
  final Money balance;
  final bool alreadyRedeemed;
}

/// Payment screens D-V (owner 2026-12-17): redeems a voucher code into the
/// rider's Movera credit. The code is never logged.
abstract interface class VoucherRepository {
  Future<VoucherRedeemed> redeem(String code, {required String idempotencyKey});
}

class ApiVoucherRepository implements VoucherRepository {
  ApiVoucherRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const path = '/api/v1/rider/vouchers/redeem';

  @override
  Future<VoucherRedeemed> redeem(
    String code, {
    required String idempotencyKey,
  }) async {
    final json = await _api.post(
      path,
      body: {'code': code},
      idempotencyKey: idempotencyKey,
    );
    Money money(Object? raw) {
      if (raw is Map &&
          raw['amountMinor'] is int &&
          raw['currency'] is String) {
        return Money(raw['amountMinor'] as int, raw['currency'] as String);
      }
      throw const FormatException('voucher_answer');
    }

    return VoucherRedeemed(
      credited: money(json['credited']),
      balance: money(json['balance']),
      alreadyRedeemed: json['alreadyRedeemed'] == true,
    );
  }
}

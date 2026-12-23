import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/vouchers/data/voucher_repository.dart';

/// Where the voucher sheet is.
enum VoucherStage { editing, submitting, added, refused }

/// Payment screens D-V (owner 2026-12-17; contract.json#promotions.vouchers):
/// one code, one redeem. "Add" works only for a code the server's pattern
/// accepts (codePattern after trim and upper case), so no request is sent for
/// an impossible code; two fast taps make one request (the stage changes
/// before anything is awaited, and the same code reuses its Idempotency-Key,
/// which never contains the code).
/// No retry loop.
///
/// [reason]: `voucher_invalid`, `voucher_expired`, `voucher_used` (also when
/// the server answers alreadyRedeemed: nothing was credited now),
/// `too_many` (429: the server stops for [retryAfter]) or `network`.
class VoucherController extends ChangeNotifier {
  VoucherController({
    required VoucherRepository repository,
    required String sheetId,
    required Future<void> Function() onCredited,
  }) : _repository = repository,
       _sheetId = sheetId,
       _onCredited = onCredited;

  final VoucherRepository _repository;
  final String _sheetId;
  final Future<void> Function() _onCredited;

  static final RegExp codePattern = RegExp(r'^[A-Z0-9-]{4,24}$');

  VoucherStage _stage = VoucherStage.editing;
  String _code = '';
  String? _reason;
  Duration? _retryAfter;
  Money? _credited;
  bool _disposed = false;

  /// Fable D-V fix B: the code never travels in a header. Each distinct code
  /// typed in this sheet gets a number; the Idempotency-Key names that number
  /// (the same code again, or a retry after "network", reuses its key).
  final Map<String, int> _codeNumbers = {};

  VoucherStage get stage => _stage;
  String? get reason => _reason;

  /// With `too_many`: how long the server asks to wait; null = it did not say.
  Duration? get retryAfter => _retryAfter;
  Money? get credited => _credited;

  /// The code as the server reads it.
  String get code => _code.trim().toUpperCase();

  bool get canSubmit =>
      _stage != VoucherStage.submitting &&
      _stage != VoucherStage.added &&
      codePattern.hasMatch(code);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// The field changed: a new code clears the last refusal.
  void codeChanged(String value) {
    if (_stage == VoucherStage.submitting || _stage == VoucherStage.added) {
      return;
    }
    _code = value;
    if (_stage == VoucherStage.refused) {
      _stage = VoucherStage.editing;
      _reason = null;
    }
    _notify();
  }

  Future<bool> submit() async {
    if (!canSubmit) return false;
    final code = this.code;
    _stage = VoucherStage.submitting;
    _reason = null;
    _notify();
    final VoucherRedeemed answer;
    try {
      answer = await _repository.redeem(
        code,
        idempotencyKey:
            'voucher:$_sheetId:${_codeNumbers.putIfAbsent(code, () => _codeNumbers.length + 1)}',
      );
    } catch (error) {
      AppLog.warning(
        'vouchers.redeem_failed',
        extra: {
          'code': error is ApiError ? error.code : '${error.runtimeType}',
          if (error is ApiError && error.reason != null) 'reason': error.reason,
        },
      );
      if (_disposed) return false;
      _stage = VoucherStage.refused;
      _retryAfter = error is ApiError ? error.retryAfter : null;
      _reason = switch (error) {
        _ when riderErrorKind(error) == RiderErrorKind.rateLimited =>
          'too_many',
        ApiError(reason: 'voucher_expired') => 'voucher_expired',
        ApiError(reason: 'voucher_used') => 'voucher_used',
        ApiError(statusCode: final int s)
            when s >= 400 && s < 500 && s != 408 =>
          'voucher_invalid',
        _ => 'network',
      };
      _notify();
      return false;
    }
    if (_disposed) return false;
    if (answer.alreadyRedeemed) {
      // No second credit (contract): say the code was used.
      _stage = VoucherStage.refused;
      _reason = 'voucher_used';
      _notify();
      return false;
    }
    _credited = answer.credited;
    _stage = VoucherStage.added;
    _notify();
    try {
      await _onCredited();
    } catch (error) {
      AppLog.warning(
        'vouchers.refresh_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

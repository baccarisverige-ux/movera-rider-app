import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart'
    deferred as platform_pay;
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Opens the Apple Pay / Google Pay sheet for [amount]; the approved pm_, or
/// null when it was closed, failed or cannot open here.
typedef DearerWalletOpener =
    Future<String?> Function({
      required String method,
      required Money amount,
      double? pickupLat,
      double? pickupLng,
    });

/// Contract 0.18.277 `cardPayments.bookedDearerWallet` (money): a ride booked
/// for later by Apple Pay / Google Pay gets dearer. The server holds nothing
/// on the old sheet's approval: it answers 402 `wallet_no_higher_price` with
/// `walletSheet:<minor>` in details. Then the sheet opens once more for that
/// price and the same change goes again with the new `paymentMethodId`.
/// Not approved: the server's refusal stands (nothing changed; the rider
/// approves the next time or chooses another method).
///
/// A ride now is never asked this way: its 402 names no price.
class DearerWallet {
  DearerWallet({
    required String? paidWith,
    required this.currency,
    required DearerWalletOpener open,
    this.pickupLat,
    this.pickupLng,
    this.isOpen,
  }) : _method = walletNameOf(paidWith) == 'Google Pay'
           ? 'google_pay'
           : 'apple_pay',
       _open = open;

  /// Only a wallet ride is asked for a sheet: Google Pay, else Apple Pay.
  final String _method;
  final String currency;
  final double? pickupLat;
  final double? pickupLng;
  final DearerWalletOpener _open;

  /// Whether the screen is still there; if not, nothing is sent after the
  /// sheet.
  final bool Function()? isOpen;

  String? _approved;

  /// The new sheet's payment method, once approved.
  String? get paymentMethodId => _approved;

  static final RegExp _price = RegExp(r'^walletSheet:(\d+)$');

  /// The price the sheet must show, or null when [error] asks for no sheet.
  static int? priceOf(ApiError error) {
    if (error.detail != 'wallet_no_higher_price') return null;
    for (final line in error.details ?? const <String>[]) {
      final found = _price.firstMatch(line.trim());
      if (found != null) return int.tryParse(found.group(1)!);
    }
    return null;
  }

  /// Sends [request]; at most one sheet per [DearerWallet].
  Future<T> send<T>(Future<T> Function(String? paymentMethodId) request) async {
    try {
      return await request(_approved);
    } on ApiError catch (error) {
      final price = priceOf(error);
      if (price == null || price <= 0 || _approved != null) rethrow;
      final id = await _open(
        method: _method,
        amount: Money(price, currency),
        pickupLat: pickupLat,
        pickupLng: pickupLng,
      );
      if (id == null || id.isEmpty || !(isOpen?.call() ?? true)) rethrow;
      _approved = id;
      return request(id);
    }
  }
}

/// The app's [DearerWalletOpener]: Stripe set up with the pickup zone's
/// public key (as the booking), then the phone's sheet. Never on the web.
DearerWalletOpener appDearerWalletOpener(ApiClient api) =>
    ({required method, required amount, pickupLat, pickupLng}) async {
      if (kIsWeb) return null;
      try {
        final config = await AppScope.instance.riderConfig.forPickup(
          pickupLat,
          pickupLng,
        );
        final key = (await ApiWalletAgreementRepository(
          api: api,
        ).read(method: method, zoneId: config.zoneId)).publishableKey;
        if (!await platformPayAvailableWithKey(key)) return null;
        await platform_pay.loadLibrary();
        final answer = await platform_pay.openWalletSheet(
          amount: amount,
          label: L10n.current.walletSheetLabel,
        );
        return answer.paymentMethodId;
      } catch (_) {
        return null;
      }
    };

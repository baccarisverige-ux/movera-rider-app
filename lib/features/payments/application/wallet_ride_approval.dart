import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart'
    deferred as platform_pay;
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What the Apple Pay / Google Pay sheet gave for a dearer change of a ride:
/// [paymentMethodId] set = approved; [cancelled] = the rider closed it;
/// neither = no sheet here, or it failed.
typedef WalletApprovalAnswer = ({String? paymentMethodId, bool cancelled});

/// Opens the sheet of [method] (`apple_pay` / `google_pay`) for the ride's
/// NEW [total]. The pickup names the zone whose public key Stripe needs.
typedef WalletRideApproval =
    Future<WalletApprovalAnswer> Function({
      required String method,
      required Money total,
      double? pickupLat,
      double? pickupLng,
    });

/// The rider closed the sheet: nothing is sent and nothing is said.
class WalletApprovalClosed implements Exception {
  const WalletApprovalClosed();
}

/// Sends a dearer change of a ride paid with Apple Pay or Google Pay
/// (contract.json#cardPayments.walletRiderApproval): on 402
/// `wallet_no_higher_price` the sheet opens ONCE for the ride's new total
/// and the request goes again; it reads [approved] and sends it as
/// walletPaymentMethodId under its own key. One object per change.
class WalletApprovedSend {
  WalletApprovedSend({
    required String? brand,
    required this.total,
    this.pickupLat,
    this.pickupLng,
    WalletRideApproval? approval,
    this.approved,
    this.isOpen,
    this.onApproved,
  }) : _method = walletWireOf(brand ?? ''),
       _approval = approval ?? appWalletRideApproval;

  final String? _method;
  final Money total;
  final double? pickupLat;
  final double? pickupLng;
  final WalletRideApproval _approval;

  /// The approval's payment method (pm_...): from this sheet, or one whose
  /// answer was lost ([approved] given: no second sheet).
  String? approved;

  /// Whether the change is still wanted when the sheet is done.
  final bool Function()? isOpen;

  /// Runs before the change goes again: a new body needs a new key.
  final void Function()? onApproved;

  Future<T> send<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on ApiError catch (error) {
      final method = _method;
      if (error.detail != 'wallet_no_higher_price' ||
          method == null ||
          approved != null) {
        rethrow;
      }
      final answer = await _approval(
        method: method,
        total: total,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
      );
      if (answer.cancelled || !(isOpen?.call() ?? true)) {
        throw const WalletApprovalClosed();
      }
      if (answer.paymentMethodId == null) rethrow;
      approved = answer.paymentMethodId;
      onApproved?.call();
    }
    return request();
  }
}

/// The app's sheet: the zone's public Stripe key first (the app may have
/// been restarted since the booking), then Apple Pay on an iPhone or Google
/// Pay on Android. Never on the web, never the other phone's wallet.
Future<WalletApprovalAnswer> appWalletRideApproval({
  required String method,
  required Money total,
  double? pickupLat,
  double? pickupLng,
}) async {
  const none = (paymentMethodId: null, cancelled: false);
  final here = switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'apple_pay',
    TargetPlatform.android => 'google_pay',
    _ => null,
  };
  if (kIsWeb || method != here) return none;
  try {
    final scope = AppScope.instance;
    final zone = await scope.riderConfig.forPickup(pickupLat, pickupLng);
    final key = (await ApiWalletAgreementRepository(
      api: scope.api,
    ).read(method: method, zoneId: zone.zoneId)).publishableKey;
    if (!await platformPayAvailableWithKey(key)) return none;
    await platform_pay.loadLibrary();
    return await platform_pay.openWalletSheet(
      amount: total,
      label: L10n.current.walletSheetLabel,
    );
  } catch (_) {
    return none;
  }
}

import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';

/// L-RIDER-DEFAULT-NOT-APPLIED (owner 2026-12-20): Choose a ride (from Home
/// and from Rebook) opens with the default the rider ticked on the Payment
/// screen, i.e. the per-profile default (`GET /rider/payment-defaults`)
/// of the current profile ([RideProfileChoice]), not the old single default.
///
/// - [read]: `defaultFor(profile).brand` in ride form (`card:<id>`, `apple`,
///   `cash`, ...). [ProfilePaymentDefaultController.defaultFor] already falls
///   back when the zone or the card cannot be used.
/// - [save]: nothing. A per-ride pick is for this ride only; the default is
///   set on the Payment screen (PUT /rider/payment-defaults), never twice.
class ProfileDefaultPaymentStore implements DefaultPaymentStore {
  ProfileDefaultPaymentStore(
    this._defaults, {
    Future<bool> Function()? loadBusiness,
  }) : _loadBusiness = loadBusiness ?? RideProfileChoice.load;

  final ProfilePaymentDefaultController _defaults;
  final Future<bool> Function() _loadBusiness;

  @override
  Future<String?> read() async {
    final business = await _loadBusiness();
    final d = await _defaults.defaultFor(
      business ? RideProfileKind.business : RideProfileKind.personal,
    );
    return d.brand;
  }

  @override
  Future<void> save(String brand) async {}
}

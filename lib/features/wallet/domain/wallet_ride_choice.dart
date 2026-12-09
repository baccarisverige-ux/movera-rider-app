import 'package:flutter/foundation.dart';

/// Owner 2026-12-09 (plan WALLET-STEPS-S2, pay-in-car wallet): the "Use
/// Movera balance on this ride" switch. ON by default, for the next ride
/// only ([resetForNewRide] after a booking). A negative balance is a debt:
/// the switch is locked ON and the debt is added to the cash due.
///
/// The choice is read by the booking once job 1 (select_ride_*) merges;
/// until then it only drives the Wallet & Payments screen.
class WalletRideChoice extends ChangeNotifier {
  bool _useBalance = true;

  /// The rider's choice (ignored while the balance is negative).
  bool get useBalance => _useBalance;

  /// Whether the switch can be changed for [balanceMinor].
  static bool lockedOn(int balanceMinor) => balanceMinor < 0;

  /// The switch as shown for [balanceMinor]: always ON with a debt.
  bool shownOn(int balanceMinor) => lockedOn(balanceMinor) || _useBalance;

  /// Sets the choice; refused (returns false) while [balanceMinor] < 0.
  bool set(bool value, {required int balanceMinor}) {
    if (lockedOn(balanceMinor)) return false;
    if (value == _useBalance) return true;
    _useBalance = value;
    notifyListeners();
    return true;
  }

  /// A new ride starts with the balance used again.
  void resetForNewRide() {
    if (_useBalance) return;
    _useBalance = true;
    notifyListeners();
  }
}

/// The app's one choice (per ride, not saved).
final walletRideChoice = WalletRideChoice();

/// What a pay-in-car ride costs with the wallet, in minor units.
@immutable
class WalletRideCash {
  const WalletRideCash({required this.walletMinor, required this.cashMinor});

  /// Taken from the balance (0 when OFF or empty; never with a debt).
  final int walletMinor;

  /// Paid to the driver in the car (fare − wallet part, + any debt).
  final int cashMinor;

  /// [fareMinor] after any discount (W5: the wallet applies after it).
  factory WalletRideCash.of({
    required int fareMinor,
    required int balanceMinor,
    required bool useBalance,
  }) {
    final fare = fareMinor < 0 ? 0 : fareMinor;
    if (balanceMinor < 0) {
      // Locked ON: the debt is paid with this ride.
      return WalletRideCash(walletMinor: 0, cashMinor: fare - balanceMinor);
    }
    if (!useBalance || balanceMinor == 0) {
      return WalletRideCash(walletMinor: 0, cashMinor: fare);
    }
    final wallet = balanceMinor < fare ? balanceMinor : fare;
    return WalletRideCash(walletMinor: wallet, cashMinor: fare - wallet);
  }

  @override
  bool operator ==(Object other) =>
      other is WalletRideCash &&
      other.walletMinor == walletMinor &&
      other.cashMinor == cashMinor;

  @override
  int get hashCode => Object.hash(walletMinor, cashMinor);

  @override
  String toString() => 'WalletRideCash(wallet $walletMinor, cash $cashMinor)';
}

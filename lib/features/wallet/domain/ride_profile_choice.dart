import 'package:flutter/foundation.dart';

/// Owner 2026-12-08 (decisions/session-2026-12-08-answers.md:87): the ride
/// profile, Personal or Business, is ONE value on the account, shared both
/// ways between Wallet & Payments > Payments and the Choose a ride badge
/// (a change in one is the change in the other). Wallet & Payments saves
/// it on the account (`WalletController.saveBusiness`); the Choose a ride
/// badge listens to this once job 1 (select_ride_*) merges.
class RideProfileChoice extends ChangeNotifier {
  bool _business = false;

  bool get business => _business;

  void set(bool business) {
    if (business == _business) return;
    _business = business;
    notifyListeners();
  }
}

/// The app's one ride profile.
final rideProfileChoice = RideProfileChoice();

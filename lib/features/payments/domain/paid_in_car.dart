import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';

/// Whether the rider pays the whole ride to the driver in the car: the
/// method is "Pay in car" and the app takes nothing itself, no card and no
/// part from Movera Wallet (owner 2026-12-23, decision 248).
bool paidInCar(String? method, {int walletMinor = 0}) =>
    method == 'cash' && walletMinor == 0;

/// Whether the app takes the whole price: a card, Apple Pay, Google Pay,
/// Movera Wallet, Klarna, Revolut Pay or Link. An unknown method: no.
bool paidInApp(String? method) =>
    method == 'wallet' ||
    isAppMethod(method) ||
    (method != null && CardHold.paysByCard(method));

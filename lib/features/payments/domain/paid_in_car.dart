/// Whether the rider pays the whole ride to the driver in the car: the
/// method is "Pay in car" and the app takes nothing itself, no card and no
/// part from Movera Wallet (owner 2026-12-23, decision 248).
bool paidInCar(String? method, {int walletMinor = 0}) =>
    method == 'cash' && walletMinor == 0;

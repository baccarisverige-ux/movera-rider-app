/// Whether the rider pays the whole ride to the driver in the car: the
/// method is "Pay in car" and the app takes nothing itself, no card and no
/// part from Movera Wallet (owner 2026-12-23, decision 248).
bool paidInCar(String? method, {int walletMinor = 0}) =>
    method == 'cash' && walletMinor == 0;

/// THE RULE for the "Pay in the car" story over the searching screen, in
/// this one place: at every booking paid in the car (decision 253).
bool showsPayInCarNote(String? method, {int walletMinor = 0}) =>
    paidInCar(method, walletMinor: walletMinor);

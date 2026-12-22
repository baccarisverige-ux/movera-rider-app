import 'package:flutter/foundation.dart';

/// Contract v0.18.229 `appPaymentMethods.methods` (P2 K5a): the ids of
/// Klarna, Revolut Pay and Link. Kept in core so the zone config can read
/// them apart from ZoneDefaults.paymentMethods; everything else about them
/// is in features/payments/domain/app_payment_methods.dart.
const List<String> kAppMethods = ['klarna', 'revolut_pay', 'link'];

/// The lock on the three (Fable 1, 2026-12-22). The app claims contract
/// 0.18.245, and a server may list these methods from 0.18.229, but this app
/// cannot book with them yet. Closed: the zone config holds none of them and
/// none is offered. Step K5b opens it here, in this one line, and claims its
/// own number.
const bool kAppMethodsOpen = false;

/// Tests only: opens the lock to prove what K5b will use. Never read in a
/// release build.
@visibleForTesting
bool? debugAppMethodsOpen;

bool get appMethodsOpen =>
    kReleaseMode ? kAppMethodsOpen : debugAppMethodsOpen ?? kAppMethodsOpen;

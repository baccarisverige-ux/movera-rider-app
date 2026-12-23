import 'package:movera_rider/core/contracts/money.dart';

/// J23b (owner decisions 185-188, 2026-12-23): a driver's claim for cleaning
/// the car after a finished ride, as the rider sees it. The driver gets all
/// of it; the rider pays it now or says "I don't agree"; it is never charged
/// by itself (no answer in 7 days = back to support).
///
/// Built ahead of contract 0.18.258: these fields follow ANSWERS.md:388 (a
/// claim on a finished ride: photos, amount, state, answer-by time). When the
/// contract is frozen, the wire names are read in the repository; nothing in
/// the app opens this page until then.
enum CleaningFeeState { open, paid, disagreed, closed }

class CleaningFeeClaim {
  const CleaningFeeClaim({
    required this.id,
    required this.tripId,
    required this.amount,
    required this.rideEndedAt,
    required this.driverFirstName,
    required this.photoUrls,
    required this.supportChecked,
    required this.answerBy,
    required this.state,
  });

  final String id;
  final String tripId;

  /// What the rider is asked to pay (support's approved amount, never more
  /// than the zone's cleaningFeeMax).
  final Money amount;

  /// When the ride ended (the page says "today at 13:52").
  final DateTime rideEndedAt;

  final String driverFirstName;

  /// The driver's photos, in the order taken.
  final List<String> photoUrls;

  /// Support looked at the photos and approved the claim.
  final bool supportChecked;

  /// The last moment to answer (7 days after support's yes).
  final DateTime answerBy;

  final CleaningFeeState state;
}

/// How the page was left.
enum CleaningFeeOutcome { paid, disagreed }

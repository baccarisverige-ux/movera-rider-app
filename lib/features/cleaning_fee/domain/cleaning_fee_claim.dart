import 'package:movera_rider/core/contracts/money.dart';

/// J23b (owner decisions 185-188, 2026-12-23): a driver's claim for cleaning
/// the car after a finished ride, as the rider sees it. The driver gets all
/// of it; the rider pays it now or says "I don't agree"; it is never charged
/// by itself (no answer in 7 days = back to support).
///
/// Wire names: contract 0.18.259 `CleaningClaim` (session D, 503113cd, NOT
/// frozen yet; to be checked against the copied contract): claimId, tripId,
/// state, amountAsked, amountApproved?, words, photos[CleaningClaimPhoto
/// {photoId, url}], askedAt, decidedAt?, answerBy?, paidAt?, canPay?,
/// canDisagree?, rideEndedAt, driverFirstName. Nothing in the app opens the page until it is frozen.
enum CleaningFeeState {
  asked,
  refused,
  approved,
  paid,
  disagreed,
  noAnswer,
  upheld,
  unknown;

  static CleaningFeeState fromWire(Object? v) => switch (v) {
    'asked' => asked,
    'refused' => refused,
    'approved' => approved,
    'paid' => paid,
    'disagreed' => disagreed,
    'no_answer' => noAnswer,
    'upheld' => upheld,
    _ => unknown,
  };
}

class CleaningFeePhoto {
  const CleaningFeePhoto({required this.photoId, required this.url});

  final String photoId;

  /// 0.18.259: a path the rider's sign-in opens (read with the token,
  /// [CleaningFeeRepository.photoBytes]), not a public link.
  final String url;

  static CleaningFeePhoto? fromWire(Object? j) {
    if (j is! Map) return null;
    final id = j['photoId'];
    final url = j['url'];
    if (id is! String || url is! String) return null;
    return CleaningFeePhoto(photoId: id, url: url);
  }
}

/// The ride the claim is about, for the page's sentence ("after your ride
/// today at 13:52 with Ahmed"). NOT in `CleaningClaim`: read from the trip
/// Contract 0.18.259 (not frozen) adds rideEndedAt and driverFirstName to
/// the claim ([CleaningFeeClaim.ride]); without them the sentence is left
/// out.
class CleaningFeeRide {
  const CleaningFeeRide({required this.endedAt, required this.driverFirstName});

  final DateTime endedAt;
  final String driverFirstName;
}

class CleaningFeeClaim {
  const CleaningFeeClaim({
    required this.claimId,
    required this.tripId,
    required this.state,
    required this.amountAsked,
    this.amountApproved,
    this.words = '',
    this.photos = const [],
    required this.askedAt,
    this.decidedAt,
    this.answerBy,
    this.paidAt,
    this.canPay,
    this.canDisagree,
    this.ride,
  });

  final String claimId;
  final String tripId;
  final CleaningFeeState state;

  /// What the driver asked.
  final Money amountAsked;

  /// What support approved (never more than the zone's cleaningFeeMax).
  final Money? amountApproved;

  /// The driver's words.
  final String words;
  final List<CleaningFeePhoto> photos;
  final DateTime askedAt;

  /// Support's decision (set = "Checked by our support").
  final DateTime? decidedAt;

  /// The last moment to answer (7 days after support's yes).
  final DateTime? answerBy;
  final DateTime? paidAt;

  /// The server's own word on the two buttons (null = by [state]).
  final bool? canPay;
  final bool? canDisagree;

  /// 0.18.259: rideEndedAt + driverFirstName (both, else null).
  final CleaningFeeRide? ride;

  /// What the rider is asked to pay: support's amount, else the driver's.
  Money get amount => amountApproved ?? amountAsked;

  bool get supportChecked => decidedAt != null;

  /// 0.18.259: approved, or upheld (support kept it after a no).
  bool get payable =>
      canPay ??
      (state == CleaningFeeState.approved || state == CleaningFeeState.upheld);

  /// 0.18.259: only from approved, before [answerBy], once (a no turns the
  /// state to disagreed).
  bool disagreeableAt(DateTime now) {
    if (canDisagree case final can?) return can;
    if (state != CleaningFeeState.approved) return false;
    final by = answerBy;
    return by == null || now.isBefore(by);
  }

  static CleaningFeeClaim? fromWire(Object? j) {
    if (j is! Map) return null;
    final id = j['claimId'];
    final trip = j['tripId'];
    final asked = _money(j['amountAsked']);
    final askedAt = DateTime.tryParse('${j['askedAt']}');
    if (id is! String || trip is! String || asked == null || askedAt == null) {
      return null;
    }
    final photos = j['photos'];
    return CleaningFeeClaim(
      claimId: id,
      tripId: trip,
      state: CleaningFeeState.fromWire(j['state']),
      amountAsked: asked,
      amountApproved: _money(j['amountApproved']),
      words: j['words'] is String ? j['words'] as String : '',
      photos: [
        if (photos is List)
          for (final p in photos) ?CleaningFeePhoto.fromWire(p),
      ],
      askedAt: askedAt,
      decidedAt: DateTime.tryParse('${j['decidedAt']}'),
      answerBy: DateTime.tryParse('${j['answerBy']}'),
      paidAt: DateTime.tryParse('${j['paidAt']}'),
      canPay: j['canPay'] is bool ? j['canPay'] as bool : null,
      canDisagree: j['canDisagree'] is bool ? j['canDisagree'] as bool : null,
      ride: switch ((
        DateTime.tryParse('${j['rideEndedAt']}'),
        j['driverFirstName'],
      )) {
        (final DateTime at, final String name) when name.isNotEmpty =>
          CleaningFeeRide(endedAt: at, driverFirstName: name),
        _ => null,
      },
    );
  }

  /// A Money object `{amountMinor, currency}` (the contract's money shape).
  static Money? _money(Object? j) {
    if (j is! Map) return null;
    final minor = j['amountMinor'];
    final currency = j['currency'];
    if (minor is! int || currency is! String) return null;
    return Money(minor, currency);
  }
}

/// How the page was left.
enum CleaningFeeOutcome { paid, disagreed }

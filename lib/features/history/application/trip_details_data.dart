import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/data/ride_feedback_repository.dart';

/// P1b (contract 0.18.226 `finish.receipt.rating226`): what the trip
/// details page reads from `GET /trips/{tripId}`.
class TripFacts {
  const TripFacts({required this.status, this.ratingStatus, this.pickedUp});

  /// `contract.json#tripStatus` (`completed`, `cancelled_by_rider`, …).
  final String status;

  /// `not_requested | pending | submitted | skipped`.
  final String? ratingStatus;

  /// True when the pickup happened; null on an older server.
  final bool? pickedUp;

  static TripFacts? tryParse(Map<String, dynamic> json) {
    final status = json['status'];
    if (status is! String) return null;
    final rating = json['ratingStatus'];
    final picked = json['pickedUp'];
    return TripFacts(
      status: status,
      ratingStatus: rating is String ? rating : null,
      pickedUp: picked is bool ? picked : null,
    );
  }
}

/// Job 4 (contract 0.18.245, `Receipt.creditNotes`): the paper of one
/// refund. The server lists only notes that exist.
class TripCreditNote {
  const TripCreditNote({
    required this.id,
    required this.number,
    required this.amount,
    required this.refundedAt,
  });

  final String id;
  final String number;
  final Money amount;
  final DateTime refundedAt;

  /// Null when a part is missing: that note is left out.
  static TripCreditNote? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['creditNoteId'];
    final number = raw['number'];
    final amount = Money.fromWire(raw['amount']);
    final at = raw['refundedAt'];
    final time = at is String ? DateTime.tryParse(at)?.toLocal() : null;
    if (id is! String || id.isEmpty || number is! String || number.isEmpty) {
      return null;
    }
    if (amount == null || time == null) return null;
    return TripCreditNote(
      id: id,
      number: number,
      amount: amount,
      refundedAt: time,
    );
  }

  static List<TripCreditNote> listOf(Object? raw) => [
    if (raw is List)
      for (final note in raw) ?tryParse(note),
  ];
}

/// P1b (contract 0.18.226 `finish.receipt.fields226`): the receipt's new
/// keys beside today's [ServerReceipt]. Every new key is optional: an older
/// server gives today's receipt and no invoice.
class TripReceipt {
  const TripReceipt({
    required this.base,
    this.startedAt,
    this.endedAt,
    this.durationSeconds,
    this.categoryLabel,
    this.driverFirstName,
    this.driverRating,
    this.cardBrand,
    this.cardLast4,
    this.pickedUp,
    this.invoiceAvailable = false,
    this.myStars,
    this.creditNotes = const [],
  });

  final ServerReceipt base;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int? durationSeconds;
  final String? categoryLabel;
  final String? driverFirstName;

  /// The public average (only with at least 5 ratings); else null.
  final double? driverRating;
  final String? cardBrand;
  final String? cardLast4;
  final bool? pickedUp;

  /// True when this trip can have an invoice: the download is shown.
  final bool invoiceAvailable;

  /// The rider's own stars on this trip; null before he rates.
  final int? myStars;

  /// Job 4: one for each refund, in the server's order; empty when the
  /// server sends none.
  final List<TripCreditNote> creditNotes;

  static TripReceipt? tryParse(Map<String, dynamic> json) {
    final base = ServerReceipt.tryParse(json);
    if (base == null) return null;
    final driver = json['driver'];
    final payment = json['payment'];
    final mine = json['myRating'];
    final duration = json['durationSeconds'];
    final category = json['categoryLabel'];
    final picked = json['pickedUp'];
    String? text(Object? map, String key) =>
        map is Map && map[key] is String && (map[key] as String).isNotEmpty
        ? map[key] as String
        : null;
    final rating = driver is Map ? driver['rating'] : null;
    final stars = mine is Map ? mine['stars'] : null;
    return TripReceipt(
      base: base,
      startedAt: _time(json['startedAt']),
      endedAt: _time(json['endedAt']),
      durationSeconds: duration is num ? duration.round() : null,
      categoryLabel: category is String && category.isNotEmpty
          ? category
          : null,
      driverFirstName: text(driver, 'firstName'),
      driverRating: rating is num ? rating.toDouble() : null,
      cardBrand: text(payment, 'brand'),
      cardLast4: text(payment, 'last4'),
      pickedUp: picked is bool ? picked : null,
      invoiceAvailable: json['invoiceAvailable'] == true,
      myStars: stars is num && stars >= 1 && stars <= 5 ? stars.round() : null,
      creditNotes: TripCreditNote.listOf(json['creditNotes']),
    );
  }

  static DateTime? _time(Object? raw) =>
      raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
}

/// What the trip details page reads and sends (tests give their own).
abstract class TripDetailsSource {
  /// `GET /trips/{tripId}`; null on any failure.
  Future<TripFacts?> trip(String tripId);

  /// `GET /trips/{tripId}/receipt`; null when there is none.
  Future<TripReceipt?> receiptOf(String tripId);

  /// `POST /trips/{tripId}/rating` with [stars]. Throws the server's refusal.
  Future<void> rate(String tripId, int stars);

  /// `GET /trips/{tripId}/invoice`: the invoice's number (made on the
  /// first read). Throws the server's refusal (409 with its reason).
  Future<String> invoiceNumber(String tripId);

  /// `GET /trips/{tripId}/invoice.pdf?lang=`: the PDF; null on 404.
  Future<List<int>?> invoicePdf(String tripId, String lang);

  /// Job 4: `GET /trips/{tripId}/credit-notes/{creditNoteId}.pdf?lang=`:
  /// the PDF of one credit note; null on 404.
  Future<List<int>?> creditNotePdf(
    String tripId,
    String creditNoteId,
    String lang,
  );

  /// `GET /trips/{tripId}/path` for the map.
  Future<TripPath?> path(String tripId);

  /// The rider's first name ("Tack för resan, Sara"); empty when unknown.
  String riderFirstName();
}

class ApiTripDetailsSource implements TripDetailsSource {
  ApiTripDetailsSource({ApiClient? api}) : _api = api ?? AppScope.instance.api;

  final ApiClient _api;

  @override
  Future<TripFacts?> trip(String tripId) async {
    if (!_api.contractWire) return null;
    try {
      return TripFacts.tryParse(await _api.get(_api.tripPath(tripId)));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<TripReceipt?> receiptOf(String tripId) async {
    if (!_api.contractWire) return null;
    try {
      return TripReceipt.tryParse(
        await _api.get(_api.tripPath(tripId, 'receipt')),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> rate(String tripId, int stars) =>
      RideFeedbackRepository(api: _api).submit(
        rideId: tripId,
        rating: stars.toDouble(),
        idempotencyKey: 'rate-$tripId-$stars',
      );

  @override
  Future<String> invoiceNumber(String tripId) async {
    final view = await _api.get(_api.tripPath(tripId, 'invoice'));
    final invoice = view['invoice'];
    final number = invoice is Map ? invoice['number'] : null;
    if (number is! String || number.isEmpty) {
      throw StateError('invoice without a number');
    }
    return number;
  }

  @override
  Future<List<int>?> invoicePdf(String tripId, String lang) =>
      _api.getBytes('${_api.tripPath(tripId, 'invoice.pdf')}?lang=$lang');

  @override
  Future<List<int>?> creditNotePdf(
    String tripId,
    String creditNoteId,
    String lang,
  ) => _api.getBytes(
    '${_api.tripPath(tripId, 'credit-notes')}/'
    '${Uri.encodeComponent(creditNoteId)}.pdf?lang=$lang',
  );

  @override
  Future<TripPath?> path(String tripId) => TripPath.load(tripId, api: _api);

  @override
  String riderFirstName() {
    try {
      return AppScope.instance.profile.profile.firstName;
    } catch (_) {
      return '';
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P1b (contract 0.18.226): the trip details page's facts, shared with its
/// receipt screen so both show the same rating.
class TripDetailsModel extends ChangeNotifier {
  TripDetailsModel({required this.source, required this.tripId});

  final TripDetailsSource source;
  final String tripId;

  TripFacts? facts;
  TripReceipt? receipt;
  bool loading = true;

  /// A rating is being sent: the stars are off.
  bool rating = false;

  /// The server's words after a refused rating, or the app's retry text.
  String? rateMessage;

  bool _refused = false;
  int? _given;
  bool _disposed = false;

  /// Reads the trip and its receipt (again after a rating).
  Future<void> load() async {
    final results = await Future.wait<Object?>([
      source.trip(tripId).catchError((_) => null),
      source.receiptOf(tripId).catchError((_) => null),
    ]);
    facts = results[0] as TripFacts?;
    receipt = results[1] as TripReceipt?;
    loading = false;
    _notify();
  }

  /// Job 4: after an invoice download. A refund before the invoice gets its
  /// credit note when the invoice is first read. No answer keeps the old one.
  Future<void> readReceiptAgain() async {
    final next = await source.receiptOf(tripId).catchError((_) => null);
    if (next == null) return;
    receipt = next;
    _notify();
  }

  /// The rider's own stars: the server's, else the ones just accepted.
  int? get myStars => receipt?.myStars ?? _given;

  /// The rating box is offered only where the server accepts a rating
  /// (contract `rating226`): pending or skipped, on a completed trip or a
  /// trip the rider ended early, and never after a refusal.
  bool get canRate {
    final f = facts;
    if (f == null || _refused || myStars != null) return false;
    if (f.ratingStatus != 'pending' && f.ratingStatus != 'skipped') {
      return false;
    }
    if (f.pickedUp == false) return false;
    return f.status == 'completed' ||
        (f.status == 'cancelled_by_rider' && receipt?.base.endedEarly == true);
  }

  /// The stars chosen, not sent yet (Fable X1: two steps, so a slip of
  /// the finger can still be changed before "Send").
  int? chosen;

  void choose(int stars) {
    if (rating || !canRate || stars < 1 || stars > 5) return;
    chosen = stars;
    _notify();
  }

  /// Sends [chosen] once (a given rating is final).
  Future<void> send() async {
    final stars = chosen;
    if (stars == null) return;
    await rate(stars);
  }

  Future<void> rate(int stars) async {
    if (rating || !canRate) return;
    rating = true;
    rateMessage = null;
    _notify();
    try {
      await source.rate(tripId, stars);
      _given = stars;
      rating = false;
      await load();
      return;
    } on ApiError catch (error) {
      if (error.statusCode != null) {
        // A refusal is final: its words, and the box closes.
        _refused = true;
        final words = error.message.trim();
        rateMessage = words.isEmpty ? L10n.current.tripRateFailed : words;
      } else {
        rateMessage = L10n.current.tripRateFailed;
      }
    } catch (_) {
      rateMessage = L10n.current.tripRateFailed;
    }
    rating = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

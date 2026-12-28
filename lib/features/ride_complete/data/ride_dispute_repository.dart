import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/mutation_attempt.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

export 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';

/// Backend seam for disputing a completed ride receipt.
///
/// The Rider submits the rider's reason but never invents a dispute result.
class RideDisputeRepository {
  RideDisputeRepository({ApiClient? api}) : _api = api ?? AppScope.instance.api;

  final ApiClient _api;
  final MutationAttempt _mutation = MutationAttempt('ride-dispute');

  /// Job 19, N3: kept, so a second try of the same message keeps its key.
  late final SupportTicketRepository _tickets = SupportTicketRepository(
    api: _api,
  );

  /// Job 19, N9: the support topic (`contract.json#support.categories`) a
  /// reason belongs to, so the right team gets it.
  static String topicFor(String reason) => switch (reason) {
    'charged_more_than_expected' ||
    'charged_twice' ||
    'wait_time_fee' ||
    'tips_question' ||
    'receipt_issue' => 'payment',
    'lost_item' => 'lost_item',
    'other' => 'other',
    _ => 'ride_dispute',
  };

  /// The ticket Movera answers on; null where the server makes none.
  Future<SupportTicketView?> submit({
    required String rideId,
    required String reason,
    String? detail,
  }) async {
    final id = rideId.trim();
    final normalizedReason = reason.trim();
    final normalizedDetail = detail?.trim();

    if (id.isEmpty || normalizedReason.isEmpty) {
      throw ArgumentError('rideId and reason are required.');
    }
    // Contract v0.9.0 (owner, 2026-10-27): a ride dispute is a support
    // ticket (`POST /support/tickets`, category [topicFor]); Movera's
    // answer comes back on the ticket.
    if (_api.contractWire) {
      // Job 19, N10: only the receipt report can be empty; it then sends its
      // own title, never the code word.
      final title = L10n.current.reportReceiptIssue;
      final text = (normalizedDetail == null || normalizedDetail.isEmpty)
          ? title
          : normalizedDetail;
      return _tickets.open(
        tripId: id,
        category: topicFor(normalizedReason),
        subject: SupportTicketRepository.subjectOf(text, fallback: title),
        text: text,
      );
    }

    final intent = '$id|$normalizedReason|${normalizedDetail ?? ''}';
    await _api.post(
      '/api/v1/rides/$id/disputes',
      body: {
        'reason': normalizedReason,
        if (normalizedDetail != null && normalizedDetail.isNotEmpty)
          'detail': normalizedDetail,
      },
      idempotencyKey: _mutation.keyFor(intent),
    );
    _mutation.succeeded(intent);
    return null;
  }
}

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract 0.18.231 `riderModeration.limitedSession.limits`: the text when a
/// message is over a limit; null for every other failure.
String? supportLimitText(AppLocalizations l, Object error) =>
    switch (error is ApiError ? error.detail : null) {
      'support_ticket_limit' => l.supportTicketLimit,
      'support_message_limit' => l.supportMessageLimit,
      SupportTicketRepository.tooLong => l.supportMessageTooLong,
      _ => null,
    };

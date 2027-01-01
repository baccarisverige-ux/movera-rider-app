import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/support/application/support_ai.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

part 'support_ticket_list.dart';
part 'support_ticket_thread.dart';

/// v0.10.4: the contract word for the ticket status (statusWords
/// ticketStatus); an unknown code reads as open. Owner 2026-12-25 "keep only
/// Fermé": `resolved` reads "Closed" too.
String supportTicketStatus(AppLocalizations l, String status) =>
    statusWord(l, 'ticketStatus', status == 'resolved' ? 'closed' : status) ??
    l.swTicketStatusOpen;

/// Job 19, N6: reads the server when the page opens, when Movera answers (a
/// push) and when the rider comes back to the app. What is shown stays until
/// the new answer is here, and stays when a read fails.
mixin _SupportRead<W extends StatefulWidget, T> on State<W> {
  T? _shown;
  bool _failedToLoad = false;
  int _reads = 0;
  StreamSubscription<String>? _answers;
  late final AppLifecycleListener _lifecycle;

  Future<T> _fetch();

  /// Whether an answer on [ticketId] changes this page.
  bool _concerns(String ticketId) => true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_read()));
    _answers = SupportUpdates.answered.listen((ticketId) {
      if (_concerns(ticketId)) unawaited(_read());
    });
    unawaited(_read());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_answers?.cancel());
    super.dispose();
  }

  Future<void> _read() => _readNow();

  /// Whether the server answered.
  Future<bool> _readNow() async {
    final read = ++_reads;
    try {
      final next = await _fetch();
      if (mounted && read == _reads) setState(() => _show(next));
      return true;
    } catch (_) {
      if (mounted && read == _reads && _shown == null) {
        setState(() => _failedToLoad = true);
      }
      return false;
    }
  }

  /// Shows [next]; a read that started earlier no longer counts.
  void _show(T next) {
    _reads++;
    _shown = next;
    _failedToLoad = false;
  }
}

/// The bubbles of [message]: the server puts the emergency number, the AI's
/// answer and its question in one message with empty lines between them, and
/// each stands alone (approved picture chat-2-4; the driver app does the
/// same).
List<String> supportBubbles(SupportTicketMessage message, String words) {
  if (message.auto != 'ai') return [words];
  final parts = [
    for (final part in words.split(RegExp(r'\n\s*\n')))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  return parts.isEmpty ? [words] : parts;
}

/// The first name of the person who wrote for Movera; null without one, and
/// for the AI. Never an e-mail.
String? supportPerson(SupportTicketMessage? message) {
  if (message?.isAi ?? false) return null;
  final name = message?.supportName?.trim() ?? '';
  return name.isEmpty || name.contains('@') ? null : name;
}

/// Who wrote it: the first name, or "Movera Support" without one.
String supportSenderLine(AppLocalizations l, SupportTicketMessage message) =>
    supportPerson(message) ?? l.supportMovera;

/// The clock under a bubble; null when the server named no time: none is
/// made up.
String? _clockOf(SupportTicketMessage message) =>
    message.at.year > 0 ? L10n.formatTime(message.at.toLocal()) : null;

/// Opens the ticket the server just made (owner 2026-12-25). The pages the
/// message was written on go: back from the conversation is Help, or the page
/// the rider began on.
void openSupportConversation(
  BuildContext context,
  SupportTicketView ticket, {
  required SupportTicketRepository repository,
  SupportRide? ride,
  SupportOpening? opening,
}) {
  final sent = ModalRoute.of(context);
  unawaited(
    Navigator.of(context).pushAndRemoveUntil(
      RightToLeftTransition<void>(
        SupportTicketThread(
          ticketId: ticket.id,
          repository: repository,
          opened: ticket,
          // The same message within a minute opens the ticket made first:
          // its own ride counts.
          ride: SupportController.tripIdOf(ride) == ticket.tripId ? ride : null,
          opening: opening,
        ),
        inPlace: opening != null,
        // Named as a push names it, so a push for this ticket finds it open.
        settings: RouteSettings(
          name: AppRoutes.supportTicket,
          arguments: ticket.id,
        ),
      ),
      (route) =>
          route != sent && route.settings.arguments != supportStep.arguments,
    ),
  );
}

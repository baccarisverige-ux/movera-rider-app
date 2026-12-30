import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Opens a support ticket (`POST /support/tickets`).
typedef RideHelpSender =
    Future<dynamic> Function({
      String? tripId,
      required String category,
      required String subject,
      required String text,
    });

/// RIDES-EXPAND (owner 2026-12-10): "Get help" on a ride card. The ride on
/// top, what it is about (the server's support topics), then his own words: a
/// support ticket on the trip, listed afterwards in Support messages.
///
/// Owner 2026-12-25 (get-help-ride-1.png, "I approve that design. Start right
/// now."): the look of the conversation. The ride's details are no longer
/// written in the rider's box; they go to support before his words, as from
/// Help.
///
/// Owner 2026-12-25 (get-help-ride-3.mp4, "Okay, approve it"): it is a
/// conversation. Movera asks, he chooses, Movera asks what happened, and only
/// then there is a field. Once the server has his words, [SupportTicketThread]
/// goes on in its place.
class RideHelpScreen extends StatefulWidget {
  const RideHelpScreen({
    super.key,
    required this.ride,
    this.topics,
    this.send,
    this.initialChoice,
    this.startedAt,
    this.endedAt,
  });

  /// When the ride began and ended, where the page before has read it.
  final DateTime? startedAt;
  final DateTime? endedAt;

  /// P1b: the topic already chosen ("Lost items" opens on lost_item);
  /// null = none, as before.
  final String? initialChoice;

  final Reservation ride;

  /// The support topics that are on (`GET /support/topics`); defaults to
  /// [SupportTicketRepository.topics].
  final Future<List<String>> Function()? topics;

  /// Defaults to [SupportTicketRepository.open].
  final RideHelpSender? send;

  /// The owner's four choices, by support topic code, in order. "Something
  /// else" (`other`) is always offered.
  static const choiceCodes = ['payment', 'ride_dispute', 'lost_item', 'other'];

  static String choiceLabel(AppLocalizations l10n, String code) =>
      switch (code) {
        'payment' => l10n.rideHelpPricePayment,
        'ride_dispute' => l10n.rideHelpDriverCar,
        'lost_item' => l10n.supportTopicLostItem,
        _ => l10n.supportTopicOther,
      };

  static String paymentOf(AppLocalizations l10n, Reservation ride) =>
      L10n.isCashLabel(ride.paymentMethod)
      ? l10n.payCash
      : paymentLabelFor(ride.paymentMethod);

  /// The message the rider starts from: the ride's details, one per line,
  /// then an empty line to write on.
  /// [price]: in place of the ride's fare (a cancelled ride's fee).
  static String prefill(
    AppLocalizations l10n,
    Reservation ride, {
    String? price,
  }) {
    return [
      l10n.rideHelpLineType(rideNameFor(ride.categoryName)),
      l10n.rideHelpLineWhen(SupportRideDetails.whenOf(ride)),
      l10n.rideHelpLineFrom(ride.pickup.label),
      l10n.rideHelpLineTo(ride.destination.label),
      l10n.rideHelpLinePrice(price ?? ReservationFormat.price(ride)),
      l10n.rideHelpLinePayment(paymentOf(l10n, ride)),
      '',
      '',
    ].join('\n');
  }

  @override
  State<RideHelpScreen> createState() => _RideHelpScreenState();
}

class _RideHelpScreenState extends State<RideHelpScreen> {
  final _story = GlobalKey<SupportStoryState>();

  final TextEditingController _message = TextEditingController();

  /// Job 19, N3: one for the screen, so a second try keeps its key.
  final SupportTicketRepository _tickets = SupportTicketRepository();

  /// The topics that are on; until they are read all are offered.
  List<String> _on = supportTopics;
  bool _topicsFailed = false;

  /// Job 19: when the topics cannot be read only "Something else" is there,
  /// so a problem picked before is let go.
  Future<void> _loadTopics() async {
    try {
      final on = await (widget.topics ?? _tickets.topics)();
      if (mounted) setState(() => _on = on);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _topicsFailed = true;
        if (!_sent && _choice != 'other') _choice = null;
      });
    }
  }

  void _readTopicsAgain() {
    setState(() {
      _topicsFailed = false;
      _on = supportTopics;
    });
    unawaited(_loadTopics());
  }

  late String? _choice = widget.initialChoice;

  /// Row L-SUPPORT-RIDER-SMALL: topics the server said are closed while
  /// this page is open; no longer offered ("Please choose another one").
  final Set<String> _closedTopics = {};
  bool _sending = false;
  bool _sent = false;
  String? _sentWords;
  String? _error;

  String get _tripId => widget.ride.reservationId.replaceFirst('ondemand-', '');

  late final SupportRide _row = SupportController.rideFor(widget.ride);

  /// SC-9: where the words are kept on the phone when the page closes.
  late final String _draftChat = SupportDraft.newChat('ride-help', _tripId);
  bool _draftRead = false;

  @override
  void initState() {
    super.initState();
    // Read also when he chose on the page before: that topic may be gone.
    unawaited(_loadTopics());
    _message.addListener(_onWords);
    unawaited(_readDraft());
  }

  Future<void> _readDraft() async {
    final kept = await SupportDraft.read(_draftChat);
    if (!mounted) return;
    _draftRead = true;
    if (kept.isNotEmpty && _message.text.isEmpty) {
      _message.text = kept;
    } else {
      _keepDraft();
    }
  }

  void _keepDraft() {
    if (_draftRead) {
      unawaited(SupportDraft.write(_draftChat, _message.text));
    }
  }

  void _onWords() {
    _keepDraft();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _message
      ..removeListener(_onWords)
      ..dispose();
    super.dispose();
  }

  bool get _canSend =>
      _choice != null && _message.text.trim().isNotEmpty && !_sending && !_sent;

  /// The ticket carries the trip id, and its text the ride's six lines before
  /// the rider's words, as a message from Help ([SupportChat]).
  Future<Object?> _send(String choice, String words) async {
    final l10n = context.l10n;
    final subject = SupportTicketRepository.subjectOf(
      '${RideHelpScreen.choiceLabel(l10n, choice)} · '
      '${rideNameFor(widget.ride.categoryName)} · '
      '${SupportRideDetails.whenOf(widget.ride)}',
      fallback: l10n.getHelpWithRide,
    );
    final text = SupportRideDetails.message(
      widget.ride,
      SupportRideDetails.priceOf(_row),
      words,
    );
    final send =
        widget.send ??
        ({
          String? tripId,
          required String category,
          required String subject,
          required String text,
        }) => _tickets.open(
          tripId: tripId,
          category: category,
          subject: subject,
          text: text,
        );
    try {
      return await send(
        tripId: _tripId,
        category: choice,
        subject: subject,
        text: text,
      );
    } on ApiError catch (error) {
      // As from Help: a ride the server does not know never stops a message.
      if (error.detail != 'trip_not_found') rethrow;
      return send(category: choice, subject: subject, text: text);
    }
  }

  Future<void> _sendTicket() async {
    final choice = _choice;
    if (choice == null || !_canSend) return;
    final l10n = context.l10n;
    final words = _message.text.trim();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final ticket = await _send(choice, words);
      // Sent: the kept words go, also when the rider left meanwhile.
      unawaited(SupportDraft.write(_draftChat, ''));
      if (!mounted) return;
      _sent = true;
      _message.clear();
      if (ticket is SupportTicketView && ticket.id.isNotEmpty) {
        openSupportConversation(
          context,
          ticket.withFirstMessage(words),
          repository: _tickets,
          ride: _row,
          opening: _story.currentState?.opening(),
        );
        return;
      }
      // The older way without a ticket: the page says that it was sent.
      setState(() {
        _sending = false;
        _sentWords = words;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        if (SupportDraft.isTopicClosed(error)) {
          _closedTopics.add(choice);
          _choice = null;
        }
        _error = error is RideDisputeNotServed
            ? l10n.reportNotOnServer
            : SupportDraft.isTopicClosed(error)
            ? l10n.supportTopicClosed
            : supportLimitText(l10n, error) ?? l10n.supportSendFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choice = _choice;
    final words = _sentWords;
    return SupportStory(
      ai: _tickets.aiFirst,
      key: _story,
      name: 'ride-help',
      ride: SupportRideDetails.of(
        _row,
      )?.lasting(widget.startedAt, widget.endedAt),
      line: _row.title,
      chosen: choice == null ? null : RideHelpScreen.choiceLabel(l10n, choice),
      choices: [
        for (final code in RideHelpScreen.choiceCodes)
          if ((code == 'other' || (!_topicsFailed && _on.contains(code))) &&
              !_closedTopics.contains(code))
            (code: code, label: RideHelpScreen.choiceLabel(l10n, code)),
      ],
      onChoose: _sent || _sending
          ? null
          : (code) => setState(() => _choice = code),
      underChoices: _topicsFailed ? _retryTopics(l10n) : null,
      after: [
        if (words != null) ...[
          SupportBubble(text: words),
          SupportBubble(
            key: const ValueKey('ride-help-sent'),
            text: l10n.rideHelpSent,
            mine: false,
          ),
        ],
      ],
      foot: SupportWriteBar(
        error: switch (_error) {
          final error? => SupportErrorLine(
            error,
            key: const ValueKey('ride-help-error'),
          ),
          null => null,
        },
        field: _sent && words != null ? _openMessages(l10n) : _composer(l10n),
      ),
    );
  }

  Widget _composer(AppLocalizations l10n) => SupportWriteField(
    fieldKey: const ValueKey('ride-help-message'),
    sendKey: const ValueKey('ride-help-send'),
    controller: _message,
    hint: l10n.supportTellWhatHappened,
    sendLabel: l10n.supportSendToMovera,
    enabled: !_sending,
    sending: _sending,
    onSend: _canSend ? _sendTicket : null,
    onDone: () {
      if (_canSend) unawaited(_sendTicket());
    },
  );

  Widget _openMessages(AppLocalizations l10n) => SupportWideButton(
    key: const ValueKey('ride-help-open-messages'),
    label: l10n.rideHelpOpenMessages,
    onPressed: () => Navigator.of(
      context,
    ).pushReplacement(RightToLeftTransition(const SupportMessages())),
  );

  Widget _retryTopics(AppLocalizations l10n) => TextButton(
    key: const ValueKey('ride-help-topics-retry'),
    onPressed: _readTopicsAgain,
    style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
    child: Text(
      l10n.tryAgain,
      style: SupportLook.text(
        14,
        weight: FontWeight.w600,
        color: SupportLook.blue,
      ),
    ),
  );
}

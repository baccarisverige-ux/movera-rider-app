import 'dart:async';

import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/support/domain/support.dart';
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
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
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
class RideHelpScreen extends StatefulWidget {
  const RideHelpScreen({
    super.key,
    required this.ride,
    this.topics,
    this.send,
    this.initialChoice,
  });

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
      l10n.rideHelpLineWhen(ReservationFormat.historyWhen(ride)),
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
  final TextEditingController _message = TextEditingController();

  /// Job 19, N3: one for the screen, so a second try keeps its key.
  final SupportTicketRepository _tickets = SupportTicketRepository();
  late Future<List<String>> _topics = _loadTopics();

  /// Job 19: when the topics cannot be read only "Something else" is there,
  /// so a problem picked before is let go.
  Future<List<String>> _loadTopics() async {
    try {
      return await (widget.topics ?? _tickets.topics)();
    } catch (_) {
      if (mounted && _choice != 'other') setState(() => _choice = null);
      rethrow;
    }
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
      '${ReservationFormat.historyWhen(widget.ride)}',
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
    final details = SupportRideDetails.of(_row);
    return RiderFixedTopPage(
      title: l10n.getHelpWithRide,
      backLabel: l10n.back,
      onBack: () => Navigator.pop(context),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  SupportLook.side,
                  RiderFixedTopPage.over(context) + 16,
                  SupportLook.side,
                  12,
                ),
                children: [
                  SupportRideCard(
                    key: const ValueKey('ride-help-ride'),
                    title: details?.type ?? _row.title,
                    ride: details,
                    when: details?.when,
                  ),
                  const SizedBox(height: 23),
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.rideHelpWhatAbout,
                        style: SupportLook.text(16.5, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  _choices(l10n),
                  if (_sentWords case final words?) ...[
                    const SizedBox(height: 18),
                    SupportBubble(text: words),
                    const SizedBox(height: 6),
                    Text(
                      l10n.rideHelpSent,
                      key: const ValueKey('ride-help-sent'),
                      style: SupportLook.text(15, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    key: const ValueKey('ride-help-error'),
                    style: SupportLook.text(13, color: const Color(0xFFB42318)),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _sent ? _openMessages(l10n) : _composer(l10n),
            ),
          ],
        ),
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
    closedLook: true,
    onDone: () {
      if (_canSend) unawaited(_sendTicket());
    },
  );

  Widget _openMessages(AppLocalizations l10n) => ButtonMinHeight(
    width: double.infinity,
    height: 52,
    child: FilledButton(
      key: const ValueKey('ride-help-open-messages'),
      onPressed: () => Navigator.of(
        context,
      ).pushReplacement(RightToLeftTransition(const SupportMessages())),
      style: FilledButton.styleFrom(
        backgroundColor: RiderLook.ink,
        shape: const StadiumBorder(),
      ),
      child: Text(
        l10n.rideHelpOpenMessages,
        textAlign: TextAlign.center,
        style: SupportLook.text(
          15.5,
          weight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    ),
  );

  Widget _choices(AppLocalizations l10n) => FutureBuilder<List<String>>(
    future: _topics,
    builder: (context, snapshot) {
      final failed = snapshot.hasError;
      final on = failed ? const <String>[] : snapshot.data ?? supportTopics;
      final codes = [
        for (final code in RideHelpScreen.choiceCodes)
          if ((code == 'other' || on.contains(code)) &&
              !_closedTopics.contains(code))
            code,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Two and two, as in the approved picture; a long name wraps.
          for (var i = 0; i < codes.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: Wrap(
                spacing: 8.7,
                runSpacing: 1,
                children: [
                  for (final code in codes.skip(i).take(2))
                    _TopicChip(
                      key: ValueKey('ride-help-choice-$code'),
                      label: RideHelpScreen.choiceLabel(l10n, code),
                      on: _choice == code,
                      onTap: _sent || _sending
                          ? null
                          : () => setState(() => _choice = code),
                    ),
                ],
              ),
            ),
          if (failed)
            TextButton(
              key: const ValueKey('ride-help-topics-retry'),
              onPressed: () => setState(() {
                _topics = _loadTopics();
              }),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: Text(
                l10n.tryAgain,
                style: SupportLook.text(
                  14,
                  weight: FontWeight.w600,
                  color: RiderLook.blue,
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// One topic: the chosen one black, the others grey, as the filters of
/// Select a ride.
class _TopicChip extends StatelessWidget {
  const _TopicChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: on,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        // 36.5 high to the eye, 44 to the finger.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3.75),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: on ? RiderLook.ink : RiderLook.card,
              borderRadius: BorderRadius.circular(18.25),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36.5, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14.5,
                  vertical: 8,
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: SupportLook.text(
                      14,
                      weight: FontWeight.w500,
                      color: on ? Colors.white : RiderLook.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show BoxParentData, RenderShiftedBox;
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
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
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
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

class _RideHelpScreenState extends State<RideHelpScreen>
    with TickerProviderStateMixin {
  /// The welcome and the choices; with a topic already chosen it stops where
  /// the choices would come.
  late final AnimationController _ask = supportClock(this, _choicesAt + .7);
  static const _choicesAt = 1.15;

  /// From his choice to the field.
  late final AnimationController _answer = supportClock(this, _fieldAt)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && !_field) {
        setState(() => _field = true);
        _rise.forward();
      }
    });
  static const _fieldAt = 2.75;
  late final AnimationController _rise;

  /// The write field is there; it stays, also when his topic was closed.
  bool _field = false;

  final _scroll = NewestMessageScroll()..opensAtEnd = false;

  /// The choices, to know where the chosen one was when it was touched.
  final _choicesBox = GlobalKey();

  /// Null: the topic was chosen on the page before.
  Offset? _from;

  final TextEditingController _message = TextEditingController();

  /// Job 19, N3: one for the screen, so a second try keeps its key.
  final SupportTicketRepository _tickets = SupportTicketRepository();
  late Future<List<String>> _topics;

  /// Job 19: when the topics cannot be read only "Something else" is there,
  /// so a problem picked before is let go.
  Future<List<String>> _loadTopics() async {
    try {
      return await (widget.topics ?? _tickets.topics)();
    } catch (_) {
      if (mounted && !_sent && _choice != 'other') setState(_chooseAgain);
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
    _rise = supportClock(this, .6);
    // Read also when he chose on the page before: that topic may be gone.
    _topics = _loadTopics()..ignore();
    _message.addListener(_onWords);
    unawaited(_readDraft());
    if (_choice == null) {
      _ask.forward();
    } else {
      unawaited(
        _ask.animateTo(_choicesAt).then((_) {
          if (mounted && _choice != null) _goOn();
        }),
      );
    }
  }

  /// He touched [code]; [chip] is where.
  void _choose(String code, BuildContext chip) {
    final box = chip.findRenderObject()! as RenderBox;
    final choices = _choicesBox.currentContext!.findRenderObject()!;
    _from = box.localToGlobal(Offset.zero, ancestor: choices);
    setState(() => _choice = code);
    _goOn();
  }

  void _goOn() {
    _answer.forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(end);
      } else {
        unawaited(
          _scroll.animateTo(
            end,
            duration: MoveraDurations.normal,
            curve: MoveraCurves.open,
          ),
        );
      }
    });
  }

  /// His topic is not offered any more: the choices are there again.
  void _chooseAgain() {
    _choice = null;
    _from = null;
    _answer.value = 0;
    _ask.forward();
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
    _ask.dispose();
    _answer.dispose();
    _rise.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _canSend =>
      _choice != null &&
      _field &&
      _message.text.trim().isNotEmpty &&
      !_sending &&
      !_sent;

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
          opening: SupportOpening(
            title: l10n.getHelpWithRide,
            hint: l10n.supportTellWhatHappened,
            top: _RideHelpTop(
              ride: _row,
              middle: Align(
                alignment: Alignment.centerRight,
                child: _ChipFace(
                  key: const ValueKey('ride-help-chosen'),
                  label: RideHelpScreen.choiceLabel(l10n, choice),
                ),
              ),
            ),
          ),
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
          _chooseAgain();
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
    return RiderFixedTopPage(
      title: l10n.getHelpWithRide,
      backLabel: l10n.back,
      onBack: () => Navigator.pop(context),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                  SupportLook.side,
                  RiderFixedTopPage.over(context) + 16,
                  SupportLook.side,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RideHelpTop(
                      ride: _row,
                      ask: _ask,
                      answer: _answer,
                      told: _choice != null,
                      middle: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (_choice == null)
                            Padding(
                              padding: const EdgeInsets.only(top: _lower),
                              child: _choices(l10n),
                            )
                          else if (_from != null)
                            Positioned(
                              top: _lower,
                              left: 0,
                              right: 0,
                              child: _leaving(l10n),
                            ),
                          if (_choice case final choice?)
                            Align(
                              alignment: Alignment.centerRight,
                              child: _chosen(l10n, choice),
                            ),
                        ],
                      ),
                    ),
                    if (_sentWords case final words?) ...[
                      SupportBubble(text: words, opening: true),
                      Text(
                        l10n.rideHelpSent,
                        key: const ValueKey('ride-help-sent'),
                        style: SupportLook.text(15, height: 1.45),
                      ),
                    ],
                  ],
                ),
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
            if (_field)
              AnimatedBuilder(
                animation: _rise,
                builder: (context, child) => ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: MediaQuery.disableAnimationsOf(context)
                        ? 1
                        : math.max(0, supportSpring(_rise.value / .6)),
                    child: child,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: _sent ? _openMessages(l10n) : _composer(l10n),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The choices stand this much lower than the chosen one ends.
  static const _lower = 3.0;

  /// His choice: from where it was touched to the right, and black.
  Widget _chosen(AppLocalizations l10n, String choice) {
    final label = RideHelpScreen.choiceLabel(l10n, choice);
    const key = ValueKey('ride-help-chosen');
    final from = _from;
    if (from == null) {
      return SupportPop(
        clock: _answer,
        at: 0,
        origin: Alignment.bottomRight,
        child: _ChipFace(key: key, label: label),
      );
    }
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _answer,
      builder: (context, _) {
        final t = _answer.value;
        return _Travel(
          from: from + const Offset(0, _lower + _ChipFace.touch),
          left: still ? 0 : 1 - supportGlide((t - .15) / .55),
          child: Transform.scale(
            scale: still || t > .2 ? 1 : 1 - .05 * math.sin(t / .2 * math.pi),
            child: _ChipFace(
              key: key,
              label: label,
              black: still ? 1 : math.min(1, t / .2),
            ),
          ),
        );
      },
    );
  }

  /// The other choices fade away.
  Widget _leaving(AppLocalizations l10n) => AnimatedBuilder(
    animation: _answer,
    builder: (context, _) {
      final gone = ((_answer.value - .1) / .25).clamp(0.0, 1.0);
      if (gone == 1 || MediaQuery.disableAnimationsOf(context)) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: 1 - gone,
            child: Transform.translate(
              offset: Offset(0, gone * 4.7),
              child: _choices(l10n, without: _choice),
            ),
          ),
        ),
      );
    },
  );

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

  /// [without]: that one has left, its place is empty.
  Widget _choices(AppLocalizations l10n, {String? without}) =>
      FutureBuilder<List<String>>(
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
            key: without == null ? _choicesBox : null,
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
                      for (final (at, code) in codes.indexed.skip(i).take(2))
                        SupportPop(
                          clock: _ask,
                          at: _choicesAt + at * .1,
                          length: .4,
                          scales: false,
                          child: Visibility.maintain(
                            visible: code != without,
                            child: _TopicChip(
                              key: ValueKey('ride-help-choice-$code'),
                              label: RideHelpScreen.choiceLabel(l10n, code),
                              onTap: _sent || _sending
                                  ? null
                                  : (chip) => _choose(code, chip),
                            ),
                          ),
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

/// The ride, Movera's welcome, [middle] (the choices or his choice) and,
/// after his choice, what Movera asks then. Without clocks all is there.
class _RideHelpTop extends StatelessWidget {
  const _RideHelpTop({
    required this.ride,
    required this.middle,
    this.ask,
    this.answer,
    this.told = true,
  });

  final SupportRide ride;
  final Widget middle;
  final Animation<double>? ask;
  final Animation<double>? answer;
  final bool told;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = SupportRideDetails.of(ride);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SupportRideCard(
          key: const ValueKey('ride-help-ride'),
          title: details?.type ?? ride.title,
          ride: details,
          when: details?.when,
        ),
        const SizedBox(height: 26),
        SupportMoveraRow(
          text: l10n.rideHelpWelcome,
          clock: ask,
          pictureAt: .4,
          bubbleAt: .5,
        ),
        const SizedBox(height: 15.4),
        middle,
        if (told) ...[
          const SizedBox(height: 23.3),
          SupportMoveraRow(
            text: l10n.rideHelpTellUs,
            clock: answer,
            pictureAt: .85,
            dotsAt: .95,
            bubbleAt: 1.98,
          ),
        ],
      ],
    );
  }
}

/// [child] on its way: [left] of the way back to [from] (measured in the
/// room it stands at the right of).
class _Travel extends SingleChildRenderObjectWidget {
  const _Travel({required this.from, required this.left, super.child});

  final Offset from;
  final double left;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTravel(from, left);

  @override
  void updateRenderObject(BuildContext context, _RenderTravel object) => object
    ..from = from
    ..left = left
    ..markNeedsLayout();
}

class _RenderTravel extends RenderShiftedBox {
  _RenderTravel(this.from, this.left) : super(null);

  Offset from;
  double left;

  @override
  void performLayout() {
    final child = this.child!
      ..layout(constraints.loosen(), parentUsesSize: true);
    final room = constraints.maxWidth;
    size = constraints.constrain(Size(room, child.size.height));
    final home = Offset(room - child.size.width, 0);
    (child.parentData! as BoxParentData).offset = home + (from - home) * left;
  }
}

/// How a choice looks: grey, and [black] when it is his.
class _ChipFace extends StatelessWidget {
  const _ChipFace({super.key, required this.label, this.black = 1});

  final String label;
  final double black;

  /// 36.5 high to the eye, 44 to the finger: this much above and below.
  static const touch = 3.75;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Color.lerp(RiderLook.card, RiderLook.ink, black),
      borderRadius: BorderRadius.circular(18.25),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36.5, minWidth: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.5, vertical: 8),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: SupportLook.text(
              14,
              weight: FontWeight.w500,
              color: Color.lerp(RiderLook.ink, Colors.white, black)!,
            ),
          ),
        ),
      ),
    ),
  );
}

/// One of the choices.
class _TopicChip extends StatelessWidget {
  const _TopicChip({super.key, required this.label, required this.onTap});

  final String label;
  final void Function(BuildContext chip)? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap == null ? null : () => onTap!(context),
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: _ChipFace.touch),
          child: _ChipFace(label: label, black: 0),
        ),
      ),
    ),
  );
}

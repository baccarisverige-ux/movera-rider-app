import 'package:flutter/material.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Opens a support ticket (`POST /support/tickets`).
typedef RideHelpSender =
    Future<void> Function({
      String? tripId,
      required String category,
      required String subject,
      required String text,
    });

/// RIDES-EXPAND (owner 2026-12-10): "Get help" on a ride card. The ride on
/// top, what it is about (the server's support topics), a message already
/// holding the ride's details, then "Send to Movera support": a support
/// ticket on the trip, listed afterwards in Support messages.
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

  /// The message the rider starts from: the ride's details, one per line,
  /// then an empty line to write on.
  static String prefill(AppLocalizations l10n, Reservation ride) {
    final payment = L10n.isCashLabel(ride.paymentMethod)
        ? l10n.payCash
        : paymentLabelFor(ride.paymentMethod);
    return [
      l10n.rideHelpLineType(rideNameFor(ride.categoryName)),
      l10n.rideHelpLineWhen(ReservationFormat.historyWhen(ride)),
      l10n.rideHelpLineFrom(ride.pickup.label),
      l10n.rideHelpLineTo(ride.destination.label),
      l10n.rideHelpLinePrice(ReservationFormat.price(ride)),
      l10n.rideHelpLinePayment(payment),
      '',
      '',
    ].join('\n');
  }

  @override
  State<RideHelpScreen> createState() => _RideHelpScreenState();
}

class _RideHelpScreenState extends State<RideHelpScreen> {
  late final TextEditingController _message = TextEditingController(
    text: RideHelpScreen.prefill(L10n.current, widget.ride),
  );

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
  String? _error;

  String get _tripId => widget.ride.reservationId.replaceFirst('ondemand-', '');

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _sendTicket() async {
    final choice = _choice;
    final text = _message.text.trim();
    if (choice == null || text.isEmpty || _sending || _sent) return;
    final l10n = context.l10n;
    final subject = SupportTicketRepository.subjectOf(
      '${RideHelpScreen.choiceLabel(l10n, choice)} · '
      '${rideNameFor(widget.ride.categoryName)} · '
      '${ReservationFormat.historyWhen(widget.ride)}',
      fallback: l10n.getHelpWithRide,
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
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await send(
        tripId: _tripId,
        category: choice,
        subject: subject,
        text: text,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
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
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: SupportHome.ink,
                ),
                tooltip: l10n.back,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  Text(
                    l10n.getHelpWithRide,
                    style: SupportHome.text(
                      26,
                      weight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _RideSummary(ride: widget.ride),
                  const SizedBox(height: 22),
                  Text(
                    l10n.rideHelpWhatAbout,
                    style: SupportHome.text(17, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  _choices(l10n),
                  const SizedBox(height: 20),
                  Text(
                    l10n.rideHelpMessage,
                    style: SupportHome.text(17, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    keyboardAppearance: MoveraKeyboard.appearance,
                    autocorrect: MoveraKeyboard.autocorrect,
                    enableSuggestions: MoveraKeyboard.enableSuggestions,
                    textInputAction: MoveraKeyboard.action,
                    key: const ValueKey('ride-help-message'),
                    controller: _message,
                    enabled: !_sent,
                    minLines: 8,
                    maxLines: 14,
                    style: SupportHome.text(14, height: 1.45),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: kReservationSoft,
                      contentPadding: const EdgeInsets.all(14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 10),
                    Text(
                      error,
                      key: const ValueKey('ride-help-error'),
                      style: SupportHome.text(13, color: Colors.red.shade700),
                    ),
                  ],
                  if (_sent) ...[
                    const SizedBox(height: 14),
                    Text(
                      l10n.rideHelpSent,
                      key: const ValueKey('ride-help-sent'),
                      style: SupportHome.text(14, weight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 54,
                ),
                child: ElevatedButton(
                  key: const ValueKey('ride-help-send'),
                  onPressed: _sent
                      ? () => Navigator.of(context).pushReplacement(
                          RightToLeftTransition(const SupportMessages()),
                        )
                      : (_choice == null || _sending ? null : _sendTicket),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kReservationCta,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFC9CED1),
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: _sending
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _sent ? l10n.rideHelpOpenMessages : l10n.rideHelpSend,
                          style: SupportHome.text(
                            15,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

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
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final code in codes)
            ChoiceChip(
              key: ValueKey('ride-help-choice-$code'),
              label: Text(RideHelpScreen.choiceLabel(l10n, code)),
              selected: _choice == code,
              onSelected: _sent ? null : (_) => setState(() => _choice = code),
              showCheckmark: false,
              labelStyle: SupportHome.text(
                14,
                weight: FontWeight.w600,
                color: _choice == code ? Colors.white : SupportHome.ink,
              ),
              selectedColor: kReservationCta,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: _choice == code ? kReservationCta : kReservationLine,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            ),
          if (failed)
            TextButton(
              key: const ValueKey('ride-help-topics-retry'),
              onPressed: () => setState(() {
                _topics = _loadTopics();
              }),
              child: Text(l10n.tryAgain),
            ),
        ],
      );
    },
  );
}

/// The ride on top of Get help: car, name, price, time and the route.
class _RideSummary extends StatelessWidget {
  const _RideSummary({required this.ride});

  final Reservation ride;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('ride-help-ride'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kReservationLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 54,
                height: 36,
                child: Image.asset(
                  ExpandableRideCard.carAsset(ride),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.directions_car_filled_rounded,
                    color: kReservationMuted,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  rideNameFor(ride.categoryName),
                  style: reservationText(15, weight: FontWeight.w700),
                ),
              ),
              Text(
                ReservationFormat.price(ride),
                style: reservationText(14, weight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            ReservationFormat.historyWhen(ride),
            style: reservationText(13, color: kReservationMuted),
          ),
          const SizedBox(height: 4),
          Text(
            '${ride.pickup.label} → ${ride.destination.label}',
            style: reservationText(13.5, weight: FontWeight.w500, height: 1.35),
          ),
        ],
      ),
    );
  }
}

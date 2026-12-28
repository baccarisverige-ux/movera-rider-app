import 'package:flutter/widgets.dart' show Locale;
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/ride_reference.dart';

final List<AppLocalizations> _languages = [
  for (final code in L10n.codes) lookupAppLocalizations(Locale(code)),
];

/// A day that was "Today" (or "Tomorrow") when the message was written is no
/// longer.
String _withoutToday(String when) {
  for (final l in _languages) {
    for (final word in [l.todayDate(''), l.tomorrowDate('')]) {
      if (when.startsWith(word)) return when.substring(word.length);
    }
  }
  return when;
}

/// What support and the rider see of the ride a message is about: the six
/// lines [RideHelpScreen.prefill] puts at the start of the message.
class SupportRideDetails {
  const SupportRideDetails({
    required this.type,
    required this.when,
    required this.from,
    required this.to,
    required this.price,
    required this.payment,
    this.number,
  });

  final String type;
  final String when;
  final String from;
  final String to;
  final String price;
  final String payment;

  /// The ride's number ([rideReference]); null: not known.
  final String? number;

  String get name => _joined([type, number]);
  String get money => _joined([price, payment]);

  static String _joined(List<String?> parts) => [
    for (final part in parts)
      if (part != null && part.trim().isNotEmpty) part.trim(),
  ].join(' · ');

  /// Of trip [tripId].
  SupportRideDetails numbered(String? tripId) {
    final id = tripId?.trim() ?? '';
    return SupportRideDetails(
      type: type,
      when: when,
      from: from,
      to: to,
      price: price,
      payment: payment,
      number: id.isEmpty ? number : rideReference(id),
    );
  }

  /// With the time it began and the time it ended, where the app has both.
  SupportRideDetails lasting(DateTime? start, DateTime? end) =>
      start == null || end == null
      ? this
      : SupportRideDetails(
          type: type,
          when:
              '${_withoutToday(ReservationFormat.cardDate(start))} · '
              '${ReservationFormat.time(start)} – ${ReservationFormat.time(end)}',
          from: from,
          to: to,
          price: price,
          payment: payment,
          number: number,
        );

  /// The day and the hour of [ride] as they are sent: support reads them on
  /// another day.
  static String whenOf(Reservation ride) =>
      _withoutToday(ReservationFormat.historyWhen(ride));

  /// Null for a ride row that carries no ride.
  static SupportRideDetails? of(SupportRide? ride) {
    final full = ride?.reservation;
    if (ride == null || full == null) return null;
    return SupportRideDetails(
      type: rideNameFor(full.categoryName),
      when: whenOf(full),
      from: L10n.place(full.pickup.label),
      to: L10n.place(full.destination.label),
      price: priceOf(ride),
      payment: RideHelpScreen.paymentOf(L10n.current, full),
    ).numbered(SupportController.tripIdOf(ride));
  }

  /// A cancelled ride reads as in the list of rides: its fee, not the fare.
  static String priceOf(SupportRide ride) {
    final full = ride.reservation;
    return full == null || ride.cancelled || ride.failed || ride.endedEarly
        ? ride.priceLabel
        : ReservationFormat.price(full);
  }

  /// [words] with the ride's lines before them. The words alone when only
  /// the lines make the message too long: the ticket itself names the ride.
  static String message(Reservation ride, String price, String words) {
    final whole =
        '${RideHelpScreen.prefill(L10n.current, ride, price: price)}$words'
            .trim();
    const most = SupportTicketRepository.maxText;
    return whole.runes.length > most && words.runes.length <= most
        ? words
        : whole;
  }

  /// The ride's lines at the start of [text], in any language of the app,
  /// and the words after them. Null when the lines are not all there, in
  /// their order, looking as the app wrote them: the caller then shows the
  /// message whole, so that no word is ever lost.
  static ({SupportRideDetails ride, String words})? read(String text) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    if (lines.length < 6) return null;
    for (final l in _languages) {
      final labels = [
        l.rideHelpLineType(''),
        l.rideHelpLineWhen(''),
        l.rideHelpLineFrom(''),
        l.rideHelpLineTo(''),
        l.rideHelpLinePrice(''),
        l.rideHelpLinePayment(''),
      ];
      final values = <String>[];
      for (final (i, label) in labels.indexed) {
        if (!lines[i].startsWith(label)) break;
        values.add(lines[i].substring(label.length).trim());
      }
      if (values.length < 6) continue;
      // An empty line stands between the ride and the rider's words; words
      // right under it may still belong to a line above.
      if (lines.length > 6 && lines[6].trim().isNotEmpty) return null;
      final [type, hour, from, to, price, payment] = values;
      if (values.any((value) => value.isEmpty) ||
          type.length > 40 ||
          payment.length > 40 ||
          price.length > 60 ||
          !_isWhen.hasMatch(hour) ||
          !_isPrice(price) ||
          _isSentence(type) ||
          _isSentence(payment)) {
        return null;
      }
      return (
        ride: SupportRideDetails(
          type: type,
          when: _withoutToday(hour),
          from: L10n.place(from),
          to: L10n.place(to),
          price: price,
          payment: payment,
        ),
        words: lines.skip(6).join('\n').trim(),
      );
    }
    return null;
  }

  static final _isWhen = RegExp(r'^.{3,40} · \d{2}:\d{2}$');

  /// "259,00 kr", "€12.50", "0,00 kr · Cancelled", "Payment failed".
  static bool _isPrice(String value) {
    final parts = value.split(' · ');
    final known = {
      for (final l in _languages) ...[
        l.supportFailed,
        l.endedEarly,
        l.supportPriceCancelled('').replaceFirst(' · ', '').trim(),
      ],
    };
    final money = RegExp(r'^[^\d\s]{0,4}\s?\d[\d\s.,]*\s?[^\d\s]{0,4}$');
    return (money.hasMatch(parts.first) || known.contains(parts.first)) &&
        parts.skip(1).every(known.contains);
  }

  /// Words the rider wrote behind a value of the app.
  static bool _isSentence(String value) =>
      value.split(RegExp(r'\s+')).length > 4 ||
      RegExp(r'[,;:!?]|\.(\s|$)').hasMatch(value);

  /// Whether the lines tell of [ride]: the same places and hour.
  bool tellsOf(Reservation ride) =>
      from == L10n.place(ride.pickup.label.trim()) &&
      to == L10n.place(ride.destination.label.trim()) &&
      when.endsWith(' · ${ReservationFormat.time(ride.pickupWallTime)}');
}

/// A ticket's subject as two lines: "Lost item" and "Movera · Mon, 21 Dec ·
/// 21:38". Any other subject stays whole, with nothing under it.
({String title, String? below}) supportSubject(String subject) {
  for (final l in _languages) {
    final topics = {
      for (final code in supportTopics) supportTopicLabel(l, code),
      for (final code in RideHelpScreen.choiceCodes)
        RideHelpScreen.choiceLabel(l, code),
    };
    for (final topic in topics) {
      if (!subject.startsWith('$topic · ')) continue;
      final rest = subject.substring(topic.length + 3).trim();
      if (rest.isEmpty) break;
      return (
        title: subject.substring(0, topic.length),
        below: rest.split(' · ').map(_withoutToday).join(' · '),
      );
    }
  }
  return (title: subject, below: null);
}

/// What the top card and the first bubble of a conversation show.
({SupportRideDetails? ride, String? first}) supportFirstMessage(
  SupportTicketView ticket,
  SupportRide? known,
) {
  final opening = ticket.spoken.firstOrNull;
  final first = opening == null || opening.fromSupport ? null : opening.text;
  final read = first == null ? null : SupportRideDetails.read(first);
  final full = known?.reservation;
  if (read == null || (full != null && !read.ride.tellsOf(full))) {
    return (
      ride: SupportRideDetails.of(known)?.numbered(ticket.tripId),
      first: first,
    );
  }
  return (ride: read.ride.numbered(ticket.tripId), first: read.words);
}

import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart'
    deferred as ride_history;
import 'package:movera_rider/features/messages/presentation/chat.dart'
    deferred as chat;
import 'package:movera_rider/features/wallet/presentation/wallet.dart'
    deferred as wallet;
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart'
    deferred as support;
import 'package:movera_rider/features/support/presentation/support_tickets.dart'
    deferred as support_tickets;
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart'
    deferred as ride_help;
import 'package:movera_rider/features/support/presentation/support_ride_details.dart'
    deferred as support_ride_details;
import 'package:movera_rider/shared/rider_look/rider_sticker.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';

/// Owner 2026-11-03 (LT-4 "load on open"): Wallet, Ride history and Chat
/// are loaded the first time they open, so the app's first download is
/// smaller. Every place that opens them goes through here; nothing else in
/// lib/ may import those screens directly, or they would be back in the
/// first download (test/perf/deferred_screens_test.dart checks it).
Widget walletAndPaymentsScreen({int initialTab = 0}) => DeferredScreen(
  load: wallet.loadLibrary,
  builder: (_) => wallet.WalletAndPaymentsScreen(initialTab: initialTab),
);

/// ACTIVITY-TAB: the defaults are today's page (menu, notifications);
/// Home's Activity tab passes Completed first, no back arrow and its own
/// "Book a ride" flow.
Widget rideHistoryScreen({
  int initialTab = 0,
  bool showBackButton = true,
  VoidCallback? onStartBooking,
  bool expandableCards = false,
  ValueChanged<Reservation>? onRebook,
}) => DeferredScreen(
  load: ride_history.loadLibrary,
  builder: (_) => ride_history.RideHistory(
    initialTab: initialTab,
    showBackButton: showBackButton,
    onStartBooking: onStartBooking,
    expandableCards: expandableCards,
    onRebook: onRebook,
  ),
);

Widget chatScreen({
  String? driverName,
  String? rideId,
  MatchedDriver? driver,
}) => DeferredScreen(
  load: chat.loadLibrary,
  builder: (_) =>
      chat.Chat(driverName: driverName, rideId: rideId, driver: driver),
);

/// A3-4 (27 Dec 2026): the support pages, with the AI's part of the chat,
/// are loaded the first time they open, as the screens above, so the rider
/// web build stays under its unchanged size limit. Every place outside the
/// support pages opens them through here (test/perf/deferred_support_test.dart
/// checks it). Same loader, same spinner and same retry as the screens above.
Widget supportHomeScreen() => DeferredScreen(
  load: support.loadLibrary,
  builder: (_) => support.SupportHome(),
);

Widget supportMessagesScreen({bool canWrite = false}) => DeferredScreen(
  load: support.loadLibrary,
  builder: (_) => support.SupportMessages(canWrite: canWrite),
);

Widget helpArticleScreen({
  required String title,
  required String body,
  String? subtitle,
  RiderSticker? sticker,
}) => DeferredScreen(
  load: support.loadLibrary,
  builder: (_) => support.HelpArticle(
    title: title,
    body: body,
    subtitle: subtitle,
    sticker: sticker,
  ),
);

Widget selectIssueScreen({required SupportRide ride}) => DeferredScreen(
  load: support.loadLibrary,
  builder: (_) => support.SelectIssue(ride: ride),
);

/// The receipt's "Report an issue": the chat about one ride with its details.
Widget supportReceiptChatScreen({
  required SupportRide ride,
  required String type,
  required String when,
  required String from,
  required String to,
  required String price,
  required String payment,
  required String? tripId,
  required Future<dynamic> Function({
    required String rideId,
    required String reason,
    String? detail,
  })
  send,
}) => DeferredScreen(
  load: () =>
      Future.wait([support.loadLibrary(), support_ride_details.loadLibrary()]),
  builder: (_) => support.SupportChat.receipt(
    ride: ride,
    receipt: support_ride_details.SupportRideDetails(
      type: type,
      when: when,
      from: from,
      to: to,
      price: price,
      payment: payment,
    ).numbered(tripId),
    send: send,
  ),
);

Widget rideHelpScreen({
  required Reservation ride,
  String? initialChoice,
  DateTime? startedAt,
  DateTime? endedAt,
}) => DeferredScreen(
  load: ride_help.loadLibrary,
  builder: (_) => ride_help.RideHelpScreen(
    ride: ride,
    initialChoice: initialChoice,
    startedAt: startedAt,
    endedAt: endedAt,
  ),
);

Widget supportTicketThreadScreen({
  required String ticketId,
  required SupportTicketRepository repository,
}) => DeferredScreen(
  load: support_tickets.loadLibrary,
  builder: (_) => support_tickets.SupportTicketThread(
    ticketId: ticketId,
    repository: repository,
  ),
);

/// Loads them all now (tests: a deferred load does not finish inside a
/// widget test's fake clock).
@visibleForTesting
Future<void> loadDeferredScreens() => Future.wait([
  wallet.loadLibrary(),
  ride_history.loadLibrary(),
  chat.loadLibrary(),
  support.loadLibrary(),
  support_tickets.loadLibrary(),
  ride_help.loadLibrary(),
  support_ride_details.loadLibrary(),
]);

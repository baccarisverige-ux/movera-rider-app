import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart'
    deferred as ride_history;
import 'package:movera_rider/features/messages/presentation/chat.dart'
    deferred as chat;
import 'package:movera_rider/features/wallet/presentation/wallet.dart'
    deferred as wallet;
import 'package:movera_rider/shared/widgets/deferred_screen.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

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

/// The chat as a page over the trip. Its name and ride tell a tapped chat
/// notice that this chat is open already.
Route<void> chatRoute({
  String? driverName,
  String? rideId,
  MatchedDriver? driver,
}) => BottomToTopTransition<void>(
  chatScreen(driverName: driverName, rideId: rideId, driver: driver),
  settings: RouteSettings(name: AppRoutes.rideChat, arguments: rideId?.trim()),
);

/// Loads all three now (tests: a deferred load does not finish inside a
/// widget test's fake clock).
@visibleForTesting
Future<void> loadDeferredScreens() => Future.wait([
  wallet.loadLibrary(),
  ride_history.loadLibrary(),
  chat.loadLibrary(),
]);

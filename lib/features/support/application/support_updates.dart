import 'dart:async';

/// Job 19, N6: says that Movera answered a ticket (a support_reply push), so
/// the support pages on the screen read it again.
abstract final class SupportUpdates {
  static final StreamController<String> _answered =
      StreamController<String>.broadcast();

  /// The ids of the answered tickets.
  static Stream<String> get answered => _answered.stream;

  static void ticketAnswered(String ticketId) => _answered.add(ticketId);
}

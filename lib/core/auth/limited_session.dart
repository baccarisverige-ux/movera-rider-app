/// Job 19, F2 step 2 (owner 2026-12-22 "Yes, he can do that"): a blocked
/// rider may write to support inside the app, and nothing else. The server
/// decides what is open; the app only asks for it at sign-in and shows the
/// support pages above the blocked screen.
///
/// NOT CONNECTED: off until the server serves the limited session
/// (`contract.json#riderModeration.limitedSession`, not released yet). Off,
/// nothing is sent and nothing is shown.
abstract final class LimitedSession {
  static bool enabled = const bool.fromEnvironment('MOVERA_LIMITED_SESSION');

  /// What the three sign-in calls send along.
  static Map<String, dynamic> get signInField => {
    if (enabled) 'limitedSession': true,
  };

  /// Whether a sign-in answer opened a limited session.
  static bool isLimited(Map<String, dynamic> answer) =>
      enabled && answer['limited'] == true;
}

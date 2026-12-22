/// Job 19, F2 step 2 (owner 2026-12-22 "Yes, he can do that"): a blocked
/// rider may write to support inside the app, and nothing else. The server
/// decides what is open; the app only asks for it at sign-in and shows the
/// support pages above the blocked screen.
///
/// Connected (contract 0.18.231 `riderModeration.limitedSession`): needs the
/// server of that contract, so this app is released after it. A build with
/// `MOVERA_LIMITED_SESSION=false` sends nothing and shows nothing.
abstract final class LimitedSession {
  static bool enabled = const bool.fromEnvironment(
    'MOVERA_LIMITED_SESSION',
    defaultValue: true,
  );

  /// What the three sign-in calls send along.
  static Map<String, dynamic> get signInField => {
    if (enabled) 'limitedSession': true,
  };

  /// Whether a sign-in answer opened a limited session.
  static bool isLimited(Map<String, dynamic> answer) =>
      enabled && answer['limited'] == true;
}

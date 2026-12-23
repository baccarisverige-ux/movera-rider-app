/// Job 19, F2 step 2 (owner 2026-12-22 "Yes, he can do that"): a blocked
/// rider may write to support inside the app, and nothing else (contract
/// 0.18.231 `riderModeration.limitedSession`). The app always asks for it at
/// sign-in; the server alone decides, so no app build switches it on or off.
abstract final class LimitedSession {
  /// What the three sign-in calls send along.
  static const Map<String, dynamic> signInField = {'limitedSession': true};

  /// Whether a sign-in answer opened a limited session.
  static bool isLimited(Map<String, dynamic> answer) =>
      answer['limited'] == true;
}

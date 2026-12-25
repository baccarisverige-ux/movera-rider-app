/// L-RIDER-SESSION-GUARD-OPEN: what this run of the app may believe of what
/// is kept on the phone. In memory only: every start begins trusted, and
/// the start check (`UserDataWipe.guardStoredSession`) decides again.
abstract final class RunTrust {
  /// False when it could not be told whose data is kept on the phone. The
  /// session stays (what the server sends is the signed-in rider's own);
  /// `PreferencesStore` then hides every rider key and keeps this run's own
  /// values in [runOnly].
  static bool get phoneData => _phoneData;
  static bool _phoneData = true;

  /// False when the stored session is known to be another rider's and could
  /// not be removed: no token is handed out, so Sign in shows.
  static bool get session => _session;
  static bool _session = true;

  /// Rider values written while [phoneData] is false: this run's own. They
  /// never reach the phone, where another rider's may still be.
  static final Map<String, Object> runOnly = <String, Object>{};

  static void distrustPhoneData() => _phoneData = false;

  static void distrustSession() {
    _session = false;
    _phoneData = false;
  }

  /// The phone's data is the signed-in rider's, or nothing is left of it.
  static void trustPhoneData() {
    _phoneData = true;
    runOnly.clear();
  }

  /// A rider just signed in: the session is a new one.
  static void trustSession() => _session = true;
}

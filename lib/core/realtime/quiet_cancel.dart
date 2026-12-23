import 'dart:async';

/// L-DRIVER-LOAD-FAILED-UNCAUGHT (as the driver app).
extension QuietCancel on StreamSubscription<Object?> {
  /// Closes a live stream. In a browser the closing carries the error of
  /// the read that was still waiting ("Load failed" when the line or the
  /// server goes away); nobody listens any more, so it is nothing to tell.
  Future<void> cancelQuietly() => cancel().then((_) {}, onError: (Object _) {});
}

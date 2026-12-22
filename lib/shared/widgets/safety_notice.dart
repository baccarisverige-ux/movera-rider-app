import 'dart:async';

import 'package:flutter/material.dart';

/// A bottom message about the rider's safety or account (the driver
/// cancelled, the account is blocked). It never waits behind another message
/// and no waiting message comes over it.
abstract final class SafetyNotice {
  static DateTime? _until;

  /// Whether one is on the screen now.
  static bool get isUp => _until?.isAfter(DateTime.now()) ?? false;

  static void show(ScaffoldMessengerState messenger, SnackBar notice) {
    // Also drops the ones still waiting their turn: they would come first.
    messenger.clearSnackBars();
    final until = DateTime.now().add(notice.duration);
    _until = until;
    unawaited(
      messenger.showSnackBar(notice).closed.then((_) {
        if (_until == until) _until = null;
      }),
    );
  }

  @visibleForTesting
  static void reset() => _until = null;
}

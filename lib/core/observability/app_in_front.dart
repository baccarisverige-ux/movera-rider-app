import 'package:flutter/widgets.dart';

/// 3B job 6 (ANSWERS 19:28): whether the app is in front now. A timer that
/// asks the server again and again asks only then; each such timer is also
/// read again on the return to the front, so nothing is missed. Before the
/// first frame (no state yet) and without a binding (a plain test) the app
/// counts as in front.
bool appInFront() {
  try {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  } catch (_) {
    return true;
  }
}

import 'dart:io' show HttpDate;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';

/// Every picture of a support chat is taken on Friday 25 December 2026 at
/// 20:41, the phone's own time, as the approved pictures of chat-2.
void pictureClock() {
  setUp(
    () => ServerClock.observeDateHeader(
      HttpDate.format(DateTime(2026, 12, 25, 20, 41, 10)),
    ),
  );
  tearDown(ServerClock.reset);
}

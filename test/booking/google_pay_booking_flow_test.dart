import 'package:flutter/foundation.dart';

import 'wallet_pay_flow_harness.dart';

/// W2 (c5): Google Pay on an Android phone at the Confirming step.
void main() => walletPayFlowTests(
  platform: TargetPlatform.android,
  brand: 'google_pay',
  wire: 'google_pay',
);

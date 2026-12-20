import 'package:flutter/foundation.dart';

import 'wallet_pay_flow_harness.dart';

/// W2 (b): Apple Pay on an iPhone at the Confirming step.
void main() => walletPayFlowTests(
  platform: TargetPlatform.iOS,
  brand: 'apple',
  wire: 'apple_pay',
);

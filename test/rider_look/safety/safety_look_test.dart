// The seven safety pages: see look_pictures.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';

import '../look_pictures.dart';
import 'safety_look_pages.dart';

void main() {
  tearDown(ServerFeatures.clear);
  lookPictures(
    {'arrived': () => const ArrivedOverMap(), ...safetyPages, ...filledPages},
    act: {'contact_editor': (tester) => tester.tap(find.text('Anna'))},
    wheels: {'pin'},
  );
}

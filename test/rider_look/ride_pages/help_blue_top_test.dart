import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../blue_top.dart';
import 'help_pages.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  blueTopTests(
    helpPages,
    fixedTop: helpPages.keys.toSet()..removeAll(['new_place', 'chat']),
  );
}

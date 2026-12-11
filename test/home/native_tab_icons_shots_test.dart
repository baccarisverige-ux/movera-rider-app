import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// TAB-BAR-ICONS: the exact pictures the iOS 26 system bar gets (66 px =
/// 22 pt at 3x), written for a look. Opt-in with the environment variable
/// NATIVE_ICON_SHOTS (output folder); skipped otherwise.
final String? _dir = Platform.environment['NATIVE_ICON_SHOTS'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native tab icons', skip: _dir == null, (t) async {
    await t.runAsync(() async {
      for (final a in const [
        AppAssets.navHomeOutline,
        AppAssets.navHomeFilled,
        AppAssets.navCardOutline,
        AppAssets.navCardFilled,
        AppAssets.navActivityClock,
        AppAssets.navActivityClockFilled,
        AppAssets.navAccountOutline,
        AppAssets.navAccountFilled,
      ]) {
        final png = await NativeGlassTabBar.debugDrawSvg(a, 66);
        File('$_dir/${a.split('/').last.replaceAll('.svg', '.png')}')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);
      }
    });
  });
}

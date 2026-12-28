import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// A drawing of the rider look on the screen, by its file
/// (`RiderSticker.pin.asset`), as `find.byIcon` was for the old line icons.
Finder findDrawing(String asset) => find.byWidgetPredicate(
  (w) =>
      w is SvgPicture &&
      w.bytesLoader is SvgAssetLoader &&
      (w.bytesLoader as SvgAssetLoader).assetName == asset,
);

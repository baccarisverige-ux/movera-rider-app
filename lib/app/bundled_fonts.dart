import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// UI-15 (history): the Poppins files the app once needed. Owner 2026-12-21:
/// the app text is now Inter, bundled as a pubspec font family
/// (assets/fonts/inter, see lib/app/theme/app_font.dart), so it never
/// downloads. This check stays for the google_fonts families still used
/// (the Urbanist wordmark, Roboto); Poppins is no longer drawn by the app.
///
/// google_fonts already prefers a bundled file over a download. Put these
/// files (from fonts.google.com, OFL) in `assets/google_fonts/` and
/// [configureBundledFonts] also switches runtime fetching off, so a first or
/// offline start draws them straight away and never calls
/// fonts.gstatic.com.
const List<String> bundledPoppinsFiles = [
  'Poppins-Light.ttf',
  'Poppins-Regular.ttf',
  'Poppins-Medium.ttf',
  'Poppins-SemiBold.ttf',
  'Poppins-Bold.ttf',
  'Poppins-ExtraBold.ttf',
  'Poppins-Black.ttf',
];

/// Turns runtime font fetching off when every file in [bundledPoppinsFiles]
/// is in the asset bundle. Returns whether it did. With any file missing it
/// leaves fetching on, so a partial bundle never shows a fallback font.
Future<bool> configureBundledFonts({AssetBundle? bundle}) async {
  final Set<String> assets;
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(
      bundle ?? rootBundle,
    );
    assets = manifest.listAssets().map((path) => path.split('/').last).toSet();
  } on Object {
    // No manifest (some test hosts): keep the package default.
    return false;
  }
  final bundled = bundledPoppinsFiles.every(assets.contains);
  if (bundled) GoogleFonts.config.allowRuntimeFetching = false;
  return bundled;
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/card_brand_label.dart';

/// The official mark files in `files/` (see README.md: source, date, terms),
/// by brand id. A brand without a file shows its name as text, as the app
/// does today; adding the official file is this one line plus its README
/// row.
const Map<String, String> brandMarkFiles = {
  'apple_pay': 'apple_pay_mark.svg',
  'google_pay': 'google_pay_mark.svg',
  'powered_by_stripe': 'powered_by_stripe_black.svg',
};

/// The official file of [brand] at [height], or null without a file (the
/// only place that loads a mark file; the CI brand gate allows it here).
Widget? brandMarkImage(String brand, {required double height, Key? key}) {
  final file = brandMarkFiles[brand];
  if (file == null) return null;
  return SvgPicture.asset('$brandMarkDir/$file', key: key, height: height);
}

/// The share of a file's width its visible mark takes. Google's file carries
/// its clear space inside it (the pill: x 170.7 – 922.7 of 1094); Apple's
/// file is the mark itself. The tile scales a file (never changes it) so
/// every visible mark is [BrandMarkTile.size] wide (SPEC: same size tiles);
/// the clear space stays in the file and in the row around the tile.
const Map<String, double> brandMarkVisibleShare = {'google_pay': 752 / 1094};

const String brandMarkDir =
    'lib/features/payments/presentation/brand_marks/files';

/// Payment screens D-2: a payment brand in its 30×30 tile (pictures
/// 1a/1l/3a). [brand] is `apple_pay`, `google_pay`, `visa`, `mastercard`
/// or another card brand.
class BrandMarkTile extends StatelessWidget {
  const BrandMarkTile(this.brand, {super.key});

  final String brand;

  static const double size = 30;

  @override
  Widget build(BuildContext context) {
    final file = brandMarkFiles[brand];
    if (file != null) {
      final width = size / (brandMarkVisibleShare[brand] ?? 1);
      return SizedBox(
        width: size,
        height: size,
        child: OverflowBox(
          maxWidth: width,
          maxHeight: width,
          child: SvgPicture.asset(
            '$brandMarkDir/$file',
            key: ValueKey('brand-mark-$brand'),
            width: width,
            fit: BoxFit.contain,
          ),
        ),
      );
    }
    return Container(
      key: ValueKey('brand-text-$brand'),
      width: size,
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE3E5E8)),
      ),
      alignment: Alignment.center,
      // No mark yet: the name as text, as the app shows it today.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          nameOf(brand),
          maxLines: 1,
          style: GoogleFonts.roboto(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF11181D),
          ),
        ),
      ),
    );
  }

  /// The brand's name as written today (no mark).
  static String nameOf(String brand) => switch (brand) {
    'google_pay' => 'Google Pay',
    'apple_pay' => 'Apple Pay',
    _ => CardBrandLabel.nameOf(brand),
  };
}

// Owner 2026-12-12 (mockup before building, round 2): "Sheet up and down
// doesn't look nice … same icons, make better, classy, simple design."
// Three options (A flat list, B soft cards, C minimal), each with the
// sheet up and down, Movera chosen, 402 x 874. A design mockup: static
// sheets drawn with the app's own icons (the chosen category's car
// picture, the blue seats person, the owner's Pay in car icon, the luggage
// icon and the pickup dot), not the live screen.
// Opt-in: CONFIRM_OPTIONS=1 flutter test --update-goldens <this file>
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

final bool _enabled = Platform.environment['CONFIRM_OPTIONS'] != null;

// One calm palette for every option: ink, one grey, hairlines, one accent.
const _ink = Color(0xFF111111);
const _grey = Color(0xFF6E6E73);
const _hair = Color(0xFFECECEE);
const _wash = Color(0xFFF5F5F7);
const _accent = Color(0xFF1A4FD6);
const _pickup = Color(0xFF079A60);

TextStyle _t(double size, {bool strong = false, Color color = _ink}) =>
    GoogleFonts.roboto(
      fontSize: size,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      color: color,
      height: 1.25,
    );

// ---- The shared pieces (same icons in every option) ----------------------

Widget _car() => const RidePicture(rideId: 'movera', imageKey: 'movera');

Widget _seats() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    const Icon(Icons.person_rounded, size: 15, color: _accent),
    const SizedBox(width: 1),
    Text('4', style: _t(13, color: _ink)),
  ],
);

Widget _pickupDot() => Container(
  width: 18,
  height: 18,
  decoration: const BoxDecoration(
    color: Color(0xFFDCEFE6),
    shape: BoxShape.circle,
  ),
  alignment: Alignment.center,
  child: Container(
    width: 10,
    height: 10,
    decoration: const BoxDecoration(color: _pickup, shape: BoxShape.circle),
  ),
);

Widget _payIcon() => Image.asset(
  AppAssets.payInCarV38,
  width: 26,
  height: 26,
  fit: BoxFit.contain,
);

Widget _luggage() => const Icon(Icons.luggage_outlined, size: 21, color: _ink);

Widget _iconBox(Widget icon) => SizedBox(width: 28, child: Center(child: icon));

/// Bags as a small segmented control: the choice is a white pill on grey.
Widget _segmented({double height = 32}) {
  const labels = ['No', '1–2', '3+'];
  return Container(
    height: height,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: _wash,
      borderRadius: BorderRadius.circular(height / 2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < labels.length; i++)
          Container(
            constraints: const BoxConstraints(minWidth: 46),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: i == 0
                ? BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(height / 2),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  )
                : null,
            child: Text(labels[i], style: _t(13.5, strong: i == 0)),
          ),
      ],
    ),
  );
}

Widget _confirm({String label = 'Confirm Movera', String? price}) => Container(
  height: 56,
  padding: const EdgeInsets.symmetric(horizontal: 20),
  decoration: BoxDecoration(
    color: _ink,
    borderRadius: BorderRadius.circular(16),
  ),
  child: Row(
    mainAxisAlignment: price == null
        ? MainAxisAlignment.center
        : MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: _t(16.5, strong: true, color: Colors.white)),
      if (price != null)
        Text(price, style: _t(16.5, strong: true, color: Colors.white)),
    ],
  ),
);

Widget _handle() => Center(
  child: Container(
    width: 36,
    height: 5,
    margin: const EdgeInsets.only(top: 8, bottom: 6),
    decoration: BoxDecoration(
      color: const Color(0xFFD9D9DC),
      borderRadius: BorderRadius.circular(3),
    ),
  ),
);

Widget _hairline({double indent = 0}) => Container(
  height: 1,
  margin: EdgeInsets.only(left: indent),
  color: _hair,
);

/// A row: an icon column, the texts, and what sits at the end.
Widget _row({
  required Widget leading,
  required String title,
  String? subtitle,
  Widget? trailing,
  double vertical = 14,
  double leadingWidth = 28,
}) => Padding(
  padding: EdgeInsets.symmetric(vertical: vertical),
  child: Row(
    children: [
      SizedBox(
        width: leadingWidth,
        child: Center(child: leading),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _t(15.5)),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle, style: _t(13, color: _grey)),
            ],
          ],
        ),
      ),
      ?trailing,
    ],
  ),
);

Widget _link(String text) => Text(text, style: _t(14.5, color: _accent));

Widget _chevron() =>
    const Icon(Icons.chevron_right_rounded, size: 22, color: Color(0xFFB0B0B5));

/// The ride: the car, the name with the seats, the times; [price] at the end.
Widget _rideRow({bool bigPrice = false, double vertical = 10}) => Padding(
  padding: EdgeInsets.symmetric(vertical: vertical),
  child: Row(
    children: [
      _car(),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Movera', style: _t(17, strong: true)),
                const SizedBox(width: 6),
                _seats(),
              ],
            ),
            const SizedBox(height: 3),
            Text('Pickup in 5 min · Arrive 16:07', style: _t(13, color: _grey)),
          ],
        ),
      ),
      Text('226 kr', style: _t(bigPrice ? 20 : 17, strong: true)),
    ],
  ),
);

// ---- The screen around the sheet ---------------------------------------

class _MapStandIn extends CustomPainter {
  const _MapStandIn();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(-20, h * 0.18), Offset(w + 20, h * 0.30), road)
      ..drawLine(Offset(w * 0.30, -20), Offset(w * 0.42, h), road)
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road)
      ..drawLine(
        Offset(w * 0.78, -20),
        Offset(w * 0.70, h),
        road..strokeWidth = 8,
      );
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

/// The screen: map, the destination pill, the pickup pin over the map's
/// free part, and [sheet] at the bottom.
Widget _screen(Widget sheet, {Color sheetColor = Colors.white}) {
  return MediaQuery(
    data: const MediaQueryData(
      size: Size(402, 874),
      padding: EdgeInsets.only(top: 62, bottom: 34),
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: Colors.white,
        child: LayoutBuilder(
          builder: (context, _) => Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _MapStandIn())),
              Positioned(
                left: 16,
                right: 16,
                top: 62,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 16,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_back_rounded, size: 22),
                      const SizedBox(width: 12),
                      Text('Odenplan', style: _t(15.5)),
                    ],
                  ),
                ),
              ),
              // The pickup pin over the map (as on the live screen).
              Positioned(
                left: 201 - 18,
                top: 250,
                child: Column(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: _pickup,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Container(width: 3, height: 14, color: _pickup),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _Sheet(color: sheetColor, child: sheet),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.child, required this.color});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A000000),
          blurRadius: 24,
          offset: Offset(0, -4),
        ),
      ],
    ),
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 34 + 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_handle(), child],
    ),
  );
}

// ---- Option A: flat list rows with thin dividers --------------------------

Widget _optionA({required bool up}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    _rideRow(),
    _hairline(),
    _row(
      leading: _pickupDot(),
      title: 'Drottninggatan 1',
      subtitle: up ? 'Main entrance' : null,
      trailing: _link('Change'),
    ),
    if (up) ...[
      _hairline(indent: 42),
      _row(leading: _luggage(), title: 'Bags', trailing: _segmented()),
      _hairline(indent: 42),
      _row(leading: _payIcon(), title: 'Pay in car', trailing: _chevron()),
    ],
    const SizedBox(height: 14),
    _confirm(price: '226 kr'),
  ],
);

// ---- Option B: soft rounded cards with subtle shadows --------------------

Widget _card(Widget child) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    boxShadow: const [
      BoxShadow(color: Color(0x0F000000), blurRadius: 14, offset: Offset(0, 3)),
    ],
  ),
  child: child,
);

Widget _optionB({required bool up}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    const SizedBox(height: 6),
    _card(_rideRow(vertical: 12)),
    const SizedBox(height: 12),
    _card(
      Column(
        children: [
          _row(
            leading: _pickupDot(),
            title: 'Drottninggatan 1',
            subtitle: 'Main entrance',
            trailing: _link('Change'),
          ),
          if (up) ...[
            _hairline(indent: 42),
            _row(leading: _luggage(), title: 'Bags', trailing: _segmented()),
            _hairline(indent: 42),
            _row(
              leading: _payIcon(),
              title: 'Pay in car',
              trailing: _chevron(),
            ),
          ],
        ],
      ),
    ),
    const SizedBox(height: 16),
    _confirm(label: 'Confirm and search'),
  ],
);

// ---- Option C: minimal ----------------------------------------------------

Widget _optionC({required bool up}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    _rideRow(bigPrice: true, vertical: 8),
    const SizedBox(height: 6),
    Row(
      children: [
        _iconBox(_pickupDot()),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            'Drottninggatan 1 · Main entrance',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _t(14.5),
          ),
        ),
        _link('Edit'),
      ],
    ),
    if (up) ...[
      const SizedBox(height: 18),
      Row(
        children: [
          _iconBox(_luggage()),
          const SizedBox(width: 14),
          Expanded(child: Text('Bags', style: _t(14.5))),
          _segmented(height: 30),
        ],
      ),
      const SizedBox(height: 18),
      Row(
        children: [
          _iconBox(_payIcon()),
          const SizedBox(width: 14),
          Expanded(child: Text('Pay in car', style: _t(14.5))),
          _link('Change'),
        ],
      ),
    ],
    const SizedBox(height: 22),
    _confirm(label: 'Confirm and search'),
  ],
);

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          ByteData.sublistView(
            File(
              '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytesSync(),
          ),
        ),
      ))
      .load();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_enabled) await _fonts();
  });

  final options = <String, (Widget Function({required bool up}), Color)>{
    'A_flat_list': (_optionA, Colors.white),
    'B_soft_cards': (_optionB, _wash),
    'C_minimal': (_optionC, Colors.white),
  };

  for (final MapEntry(key: name, value: (option, sheet)) in options.entries) {
    for (final up in [true, false]) {
      final state = up ? 'up' : 'down';
      testWidgets('confirm sheet option $name, sheet $state', skip: !_enabled, (
        tester,
      ) async {
        debugDisableShadows = false;
        tester.view.physicalSize = const Size(402, 874);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('shot'),
            child: _screen(option(up: up), sheetColor: sheet),
          ),
        );
        await precacheShownImages(tester);
        await tester.pump();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(const ValueKey('shot')),
          matchesGoldenFile(
            'goldens/confirm_sheet_option_${name}_${state}_402x874.png',
          ),
        );
        debugDisableShadows = true;
      });
    }
  }
}

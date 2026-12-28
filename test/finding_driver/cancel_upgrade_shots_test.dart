import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// v0.18.186 screenshots for the owner (contract.json#upgradeWhileSearching,
/// #cancelScreens): the new rider cancel sheets and the upgrade card, the
/// real widgets on a plain map stand-in (map tiles do not draw in a test).
/// Placeholder amounts (the app shows the server's). Opt-in:
/// `CANCEL_SHOTS=<dir> POPPINS=<dir> flutter test <this>`; CI writes nothing.
final String? _dir = Platform.environment['CANCEL_SHOTS'];
final String _poppins = Platform.environment['POPPINS'] ?? '';

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
    ('Roboto', 'Regular'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(bytes('$_poppins/Poppins-$file.ttf'))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

class _Map extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-20, 160), Offset(size.width + 20, 230), road);
    canvas.drawLine(const Offset(80, -20), const Offset(150, 900), road);
    canvas.drawLine(const Offset(-20, 480), Offset(size.width + 20, 400), road);
    canvas.drawLine(const Offset(290, -20), const Offset(250, 900), road);
    final c = Offset(size.width / 2, 300);
    canvas.drawCircle(c, 110, Paint()..color = const Color(0x0A111111));
    canvas.drawCircle(c, 70, Paint()..color = const Color(0x0F111111));
    canvas.drawCircle(c, 11, Paint()..color = Colors.white);
    canvas.drawCircle(c, 7, Paint()..color = const Color(0xFF111111));
  }

  @override
  bool shouldRepaint(_Map old) => false;
}

Widget _screen(Widget sheet, {bool scrim = true}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  home: Scaffold(
    body: Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: _Map())),
        if (scrim)
          const Positioned.fill(child: ColoredBox(color: Color(0x61000000))),
        Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDADDE0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  sheet,
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 11, 29, 12);
  UpgradeQuote quote() => UpgradeQuote.fromJson({
    'kind': 'category',
    'tripId': 'trp_1',
    'fromCategoryId': 'economy',
    'toCategoryId': 'priority',
    'upgradeQuoteId': 'qte_1',
    'fare': {'amountMinor': 33900, 'currency': 'SEK'},
    'difference': {'amountMinor': 8000, 'currency': 'SEK'},
    'etaMinutes': 4,
    'expiresAt': now.add(const Duration(seconds: 30)).toIso8601String(),
    'validitySeconds': 30,
  })!;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await _fonts();
    L10n.use('sv');
  });
  tearDownAll(() => L10n.use('en'));

  Future<void> shoot(
    WidgetTester tester,
    Widget app,
    String name, {
    Future<void> Function()? before,
  }) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: app));
    await tester.pump();
    if (before != null) await before();
    await tester.pump();
    final render =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_dir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('rider shots', skip: _dir == null, (tester) async {
    await shoot(
      tester,
      _screen(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(
                builder: (c) => Text(
                  c.l10n.scSearchingTitle,
                  style: GoogleFonts.poppins(
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Builder(
                builder: (c) => Text(
                  c.l10n.scSearchingSub,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    color: const Color(0xFF6B7075),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              UpgradeSearchCard(
                quote: quote(),
                categoryName: 'Priority',
                onSwitch: () {},
              ),
            ],
          ),
        ),
        scrim: false,
      ),
      'rider-searching-upgrade-card',
    );
    await shoot(
      tester,
      _screen(
        CancelRideSheet(
          takingLonger: true,
          upgradeCard: UpgradeCountdownCard(
            quote: quote(),
            categoryName: 'Priority',
            clock: () => now.add(const Duration(seconds: 11)),
            onSwitch: () {},
          ),
        ),
      ),
      'rider-searching-taking-long-upgrade',
    );
    await shoot(
      tester,
      _screen(const CancelRideSheet(takingLonger: false)),
      'rider-searching-cancel-reasons',
      before: () async {
        await tester.tap(
          find.byKey(const ValueKey('cancel-reason-requested_by_mistake')),
        );
      },
    );
    await shoot(
      tester,
      _screen(
        UpgradeConfirmSheet(
          quote: quote(),
          fromName: 'Movera',
          toName: 'Priority',
          currentFare: const Money(25900, 'SEK'),
        ),
      ),
      'rider-searching-switch-confirm',
    );
    await shoot(
      tester,
      _screen(
        const RideCancelledSheet(
          route: 'Exempelgatan 1 → Centralstationen',
          fee: 'Ingen avgift',
        ),
        scrim: false,
      ),
      'rider-searching-cancelled',
    );
    await shoot(
      tester,
      _screen(
        Builder(
          builder: (c) => CancelReasonSheet(
            phase: CancelPhase.matched,
            subtitle: c.l10n.cancelBodyMatched,
            note: c.l10n.scCancelOnWayFreeNote('2', '35 kr'),
          ),
        ),
      ),
      'rider-driver-on-way-cancel',
    );
    await shoot(
      tester,
      _screen(
        Builder(
          builder: (c) => CancelReasonSheet(
            phase: CancelPhase.matched,
            subtitle: c.l10n.scCancelArrivedSub,
            note: c.l10n.scCancelArrivedNoShowNote('65 kr'),
            confirmLabel: c.l10n.scCancelWithFee('65 kr'),
          ),
        ),
      ),
      'rider-driver-arrived-cancel',
    );
    await shoot(
      tester,
      _screen(
        Builder(
          builder: (c) => CancelReasonSheet(
            phase: CancelPhase.reservation,
            subtitle: 'Lör 6 dec · 08:30 · Movera',
            note: c.l10n.scCancelScheduledNote('1 h', '50 kr'),
          ),
        ),
      ),
      'rider-scheduled-cancel',
      before: () async =>
          tester.tap(find.byKey(const ValueKey('cancel-reason-plans_changed'))),
    );
  });

  // Owner 2026-11-30 ("when clic pickup incorrect Ask same way to adjust
  // pickup"): "Adjust pickup instead?" on both cancel sheets, sv and en.
  testWidgets('adjust pickup shots', skip: _dir == null, (tester) async {
    for (final lang in ['sv', 'en']) {
      L10n.use(lang);
      final pickupText = L10n.current.cancelReasonPickupIncorrect;
      Future<void> pickPickup() async {
        await tester.ensureVisible(find.text(pickupText));
        await tester.pump();
        await tester.tap(find.text(pickupText));
        await tester.pump();
      }

      await shoot(
        tester,
        _screen(
          CancelReasonSheet(
            phase: CancelPhase.matched,
            offerDestinationChange: true,
            offerPickupAdjust: true,
            note: L10n.current.cancelledNoFee,
          ),
        ),
        'cancel-adjust-pickup/$lang-driver-on-the-way',
        before: pickPickup,
      );
      await shoot(
        tester,
        _screen(CancelRideSheet(takingLonger: false, onAdjustPickup: () {})),
        'cancel-adjust-pickup/$lang-searching',
        before: pickPickup,
      );
    }
    L10n.use('sv');
  });

  // Owner 2026-11-30 ("Also can show at any Time when try to cancel"): the
  // searching "Cancel ride?" sheet with the upgrade card, sv and en.
  testWidgets('upgrade card on the cancel sheet shots', skip: _dir == null, (
    tester,
  ) async {
    for (final lang in ['sv', 'en']) {
      L10n.use(lang);
      await shoot(
        tester,
        _screen(
          SizedBox(
            height: 800,
            child: CancelRideSheet(
              takingLonger: false,
              upgradeCard: UpgradeCountdownCard(
                quote: quote(),
                categoryName: 'Priority',
                clock: () => now,
                showCountdown: false,
                onSwitch: () {},
              ),
            ),
          ),
        ),
        'cancel-adjust-pickup/upgrade-card-$lang',
      );
    }
    L10n.use('sv');
  });
}

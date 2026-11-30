import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/movera_park_game.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// v0.18.192 screenshots for the owner (contract.json#searchingSheet): the
/// real searching sheet v2 widgets, iPhone 15 size (393 x 852, safe area
/// 59 / 34) on a plain map stand-in (map tiles do not draw in a test).
/// Opt-in: `SHEET_SHOTS=<dir> POPPINS=<dir> flutter test <this>`.
final String? _dir = Platform.environment['SHEET_SHOTS'];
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
    canvas.drawLine(const Offset(290, -20), const Offset(250, 900), road);
    final c = Offset(size.width / 2, 200);
    canvas.drawCircle(c, 11, Paint()..color = Colors.white);
    canvas.drawCircle(c, 7, Paint()..color = const Color(0xFF111111));
  }

  @override
  bool shouldRepaint(_Map old) => false;
}

const _assets = [
  'assets/images/searching/card_safety.jpg',
  'assets/images/searching/card_payment.jpg',
  'assets/images/searching/card_places.jpg',
  'assets/images/searching/card_game.jpg',
  'assets/images/searching/popup_clock.jpg',
  'assets/images/searching/park_car.png',
];

Widget _app(Widget body) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('sv'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: const MediaQueryData(
      size: Size(393, 852),
      padding: EdgeInsets.only(top: 59, bottom: 34),
      viewPadding: EdgeInsets.only(top: 59, bottom: 34),
    ),
    child: Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _Map())),
          body,
        ],
      ),
    ),
  ),
);

Widget _sheet(List<Widget> children, {double top = 250}) => Positioned(
  left: 0,
  right: 0,
  top: top,
  bottom: 0,
  child: Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: [
        BoxShadow(
          color: Color(0x1F162C36),
          blurRadius: 24,
          offset: Offset(0, -6),
        ),
      ],
    ),
    child: ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: double.infinity,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7EBEE),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    ),
  ),
);

List<Widget> _top({bool raiseOpen = false}) => [
  Text(
    'Söker förare',
    style: GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.w700),
  ),
  Text(
    'Din förfrågan är aktiv. Spela gärna medan du väntar.',
    style: GoogleFonts.poppins(fontSize: 13.5, color: const Color(0xFF666666)),
  ),
  const SizedBox(height: 12),
  const SearchProgressLine(value: 0.7),
  const SizedBox(height: 14),
  RaiseBidRow(
    priceText: '259 kr',
    steps: const [20, 40, 60],
    stepLabel: (s) => '+$s kr',
    initiallyOpen: raiseOpen,
    onRaise: (_) {},
  ),
  const SizedBox(height: 12),
  SearchAddressCard(
    category: 'Movera',
    meetAt: 'Möt vid Klockarvägen 35',
    payLine: 'Betala i bilen · 259 kr',
    onAddStop: () {},
    onMenu: () {},
  ),
  const SizedBox(height: 16),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
    await tester.runAsync(() async {
      final ctx = key.currentContext!;
      for (final a in _assets) {
        await precacheImage(AssetImage(a), ctx);
      }
    });
    await tester.pump();
    if (before != null) await before();
    await tester.pump();
    final render =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_dir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('searching sheet v2 shots', skip: _dir == null, (tester) async {
    debugDisableShadows = false;
    final cards = const SearchingSheetSettings().shown;
    final stackKey = GlobalKey<SearchingCardStackState>();
    Widget stack() => SearchingCardStack(
      key: stackKey,
      cards: cards,
      lang: 'sv',
      autoAdvanceSeconds: 0,
      onAction: (_) {},
    );
    await shoot(
      tester,
      _app(_sheet([..._top(), stack()])),
      'sheet-raise-closed-sv',
    );
    await shoot(
      tester,
      _app(_sheet([..._top(raiseOpen: true), stack()])),
      'sheet-raise-open-sv',
    );
    for (var i = 0; i < cards.length; i++) {
      await shoot(
        tester,
        _app(_sheet([..._top(), stack()], top: 70)),
        'stack-${i + 1}-${cards[i].id}-sv',
        before: () async {
          for (var k = 0; k < i; k++) {
            stackKey.currentState!.go(1);
            await tester.pumpAndSettle();
          }
        },
      );
    }
    await shoot(
      tester,
      _app(_sheet([..._top(), stack()], top: 70)),
      'stack-3d-transition-sv',
      before: () async => stackKey.currentState!.showTransition(0.45),
    );
    final gameKey = GlobalKey<MoveraParkGameState>();
    await shoot(
      tester,
      _app(
        Positioned(
          left: 12,
          right: 12,
          bottom: 46,
          height: 420,
          child: MoveraParkGame(
            key: gameKey,
            random: math.Random(3),
            onClose: () {},
          ),
        ),
      ),
      'game-playing-sv',
      before: () async => gameKey.currentState!.freezeDriving(0.45),
    );
    final now = DateTime.now();
    final quote = UpgradeQuote.fromJson({
      'kind': 'category',
      'tripId': 'trp_1',
      'fromCategoryId': 'economy',
      'toCategoryId': 'priority',
      'upgradeQuoteId': 'qte_1',
      'fare': {'amountMinor': 32500, 'currency': 'SEK'},
      'difference': {'amountMinor': 6600, 'currency': 'SEK'},
      'etaMinutes': 4,
      'expiresAt': now.add(const Duration(seconds: 30)).toIso8601String(),
      'validitySeconds': 30,
    })!;
    await shoot(
      tester,
      _app(
        Positioned(
          left: 16,
          right: 16,
          bottom: 58,
          child: UpgradePopupCard(
            quote: quote,
            categoryName: 'Priority',
            until: now.add(const Duration(seconds: 22)),
            seconds: 25,
            clock: () => now,
            onSwitch: () {},
            onClose: () {},
          ),
        ),
      ),
      'popup-clock-sv',
    );
    debugDisableShadows = true;
  });
}

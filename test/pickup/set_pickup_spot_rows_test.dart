// Owner 2026-12-23 (decisions 231 to 237, picture
// set-pickup-open-final-2026-12-23.png): the pulled-up part of Set pickup
// is a quiet list; payment and trip are only to read here.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';

Finder _key(String name) => find.byKey(ValueKey('set-pickup-$name'));
Finder _in(String name, Finder what) =>
    find.descendant(of: _key(name), matching: what);

void main() {
  setUpAll(loadRealFonts);
  late GeolocatorPlatform before;
  final enabled = RideProfileChip.enabled;
  final load = RideProfileChip.loadBusiness;
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    before = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = HereGeolocator(pickupHome);
    RideProfileChip.enabled = () => true;
    RideProfileChip.loadBusiness = () async => false;
  });
  tearDown(() {
    GeolocatorPlatform.instance = before;
    RideProfileChip.enabled = enabled;
    RideProfileChip.loadBusiness = load;
  });

  Future<void> up(SpotStand stand) async {
    await stand.tester.tap(_key('handle'));
    await stand.settle(6);
  }

  testWidgets('as the picture: words from 32, values to 32, rows of 40, the '
      'choices as plain words', (tester) async {
    final stand = SpotStand(tester);
    await stand.open(entrances: true, destination: 'Klockarvägen 92B, 15138 S');
    await up(stand);
    final top = tester.getRect(_key('address-row')).bottom;
    final sheet = tester.getRect(_key('sheet'));

    final main = tester.getRect(find.text('Main entrance'));
    expect(main.left, 32);
    expect(main.top - top, closeTo(12, .6));
    expect(find.textContaining('(approximate)'), findsNothing);
    expect(find.text('On map'), findsNothing);
    final style = tester.widget<Text>(find.text('Main entrance')).style!;
    expect((style.fontSize, style.fontWeight), (14, FontWeight.w500));
    expect(style.color, const Color(0xFF55555A));
    final line = tester.getRect(_key('spots-line'));
    expect((line.left, line.right, line.height), (32, 402 - 32, 1));

    var last = 0.0;
    for (final (row, word, value) in [
      ('destination', 'Drop-off', 'Klockarvägen 92B'),
      ('bags-row', 'Bags', '3+'),
      ('pay-row', 'Payment', 'Pay in car'),
      ('trip-row', 'Trip', 'Personal'),
    ]) {
      final left = tester.getRect(_in(row, find.text(word)));
      final right = tester.getRect(_in(row, find.text(value)));
      expect(left.left, 32, reason: row);
      expect(
        right.right,
        closeTo(row == 'bags-row' ? 402 - 32 - 13 : 402 - 32, 2),
        reason: row,
      );
      if (last > 0) expect(left.center.dy - last, closeTo(40, .6), reason: row);
      last = left.center.dy;
      final grey = tester.widget<Text>(_in(row, find.text(word))).style!;
      expect((grey.fontSize, grey.fontWeight), (15, FontWeight.w400));
      expect(grey.color, const Color(0xFF77777C));
      if (row == 'bags-row') continue;
      final black = tester.widget<Text>(_in(row, find.text(value))).style!;
      expect((black.fontSize, black.fontWeight), (15, FontWeight.w500));
      expect(black.color, const Color(0xFF111111));
    }
    expect(
      find.descendant(of: _key('sheet'), matching: find.byType(Icon)),
      findsNothing,
    );
    expect(sheet.bottom, 874);
    await stand.close();
  });

  testWidgets('a pickup choice: a tap takes it, it turns black, its words '
      'stay full for the screen reader and the driver', (tester) async {
    final semantics = tester.ensureSemantics();
    final stand = SpotStand(tester);
    await stand.open(entrances: true);
    await up(stand);
    expect(
      find.bySemanticsLabel(RegExp(r'^Main entrance \(approximate\), ')),
      findsOneWidget,
    );
    expect(
      tester.getSize(_key('spot-entrance-main')).height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(_key('spot-entrance-main'));
    await stand.settle(20);
    if (_key('spot-entrance-main').hitTestable().evaluate().isEmpty) {
      await up(stand);
    }
    expect(
      tester.widget<Text>(find.text('Main entrance')).style!.color,
      const Color(0xFF111111),
    );
    await tester.tap(_key('confirm'));
    await stand.settle();
    expect(stand.result!.address, contains('Main entrance (approximate)'));
    await stand.close();
    semantics.dispose();
  });

  testWidgets('payment and trip are only to read: no tap, no arrow, no '
      'button', (tester) async {
    final semantics = tester.ensureSemantics();
    final stand = SpotStand(tester);
    await stand.open();
    await up(stand);
    for (final row in ['pay-row', 'trip-row']) {
      await tester.tap(_key(row), warnIfMissed: false);
      await stand.settle(4);
      expect(_in(row, find.byType(Icon)), findsNothing);
      expect(_in(row, find.byType(InkWell)), findsNothing);
      expect(_in(row, find.byType(GestureDetector)), findsNothing);
    }
    expect(stand.paymentOpened, 0);
    expect(find.byType(RideProfileChip), findsNothing);
    for (final said in ['Payment\nPay in car', 'Trip\nPersonal']) {
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp(said)));
      expect(node.getSemanticsData().flagsCollection.isButton, isFalse);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    }
    await stand.close();
    semantics.dispose();
  });

  testWidgets('bags: the chosen one black, 44 to touch, and it reaches the '
      'booking', (tester) async {
    final semantics = tester.ensureSemantics();
    final stand = SpotStand(tester);
    await stand.open();
    await up(stand);
    BoxDecoration pill(int i) =>
        tester
                .widget<AnimatedContainer>(
                  _in('bags-$i', find.byType(AnimatedContainer)),
                )
                .decoration!
            as BoxDecoration;
    expect(pill(0).color, const Color(0xFF111111));
    expect(pill(1).color, const Color(0xFFF3F3F3));
    for (var i = 0; i < 3; i++) {
      final touch = tester.getSize(_key('bags-$i'));
      expect(touch.width, greaterThanOrEqualTo(44));
      expect(touch.height, greaterThanOrEqualTo(44));
      expect(
        tester.getSize(_in('bags-$i', find.byType(AnimatedContainer))).height,
        34,
      );
    }
    await tester.tap(_key('bags-2'));
    await stand.settle(4);
    expect(pill(2).color, const Color(0xFF111111));
    expect(pill(0).color, const Color(0xFFF3F3F3));
    expect(
      tester.widget<Text>(_in('bags-2', find.text('3+'))).style!.color,
      Colors.white,
    );
    await tester.tap(_key('confirm'));
    await stand.settle();
    expect(stand.result!.bagLevel, 2);
    await stand.close();
    semantics.dispose();
  });

  testWidgets('what else can stand here keeps its place: stops, wallet, '
      'promotion, a card\'s line, the company', (tester) async {
    RideProfileChip.loadBusiness = () async => true;
    final stand = SpotStand(tester);
    await stand.open(
      stops: const ['Odenplan, Stockholm', 'Alby Centrum, Norsborg'],
      payment: const SetPickupPayment(
        brand: 'visa',
        name: 'Visa •••• 4242',
        detail: 'Pays when the search starts',
      ),
      fare: const SetPickupFare(
        totalKr: 231,
        discountKr: 20,
        promotionPercent: 10,
        quoteId: 'q1',
        lockMeters: 300,
      ),
    );
    await up(stand);
    expect(
      _in('destination', find.text('via Odenplan · Alby Centrum')),
      findsOneWidget,
    );
    expect(_in('pay-row', find.text('Visa •••• 4242')), findsOneWidget);
    expect(
      _in('pay-row', find.text(L10n.current.paysWhenSearchStarts)),
      findsOneWidget,
    );
    expect(_in('pay-row', _key('promotion')), findsOneWidget);
    expect(_in('trip-row', find.text('Business')), findsOneWidget);
    await stand.close();
  });

  testWidgets('paid by the wallet: said under the payment', (tester) async {
    final stand = SpotStand(tester);
    await stand.open(
      fare: const SetPickupFare(totalKr: 231, walletKr: 231, quoteId: 'q1'),
    );
    await up(stand);
    final part = tester.widget<Text>(_key('wallet-part'));
    expect(part.data, contains('Movera Wallet'));
    expect(part.data, contains('Nothing more to pay'));
    await stand.close();
  });

  testWidgets('no trip row while the Business profile is switched off', (
    tester,
  ) async {
    RideProfileChip.enabled = () => false;
    final stand = SpotStand(tester);
    await stand.open();
    await up(stand);
    expect(_key('trip-row'), findsNothing);
    expect(_key('pay-row'), findsOneWidget);
    await stand.close();
  });

  group('never cut', () {
    const long = 'Stora Badhusgatan och Lilla Nygatan 118 B, 151 38 Södertälje';
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.35),
      (Size(320, 568), 2.0),
      (Size(402, 874), 2.0),
      (Size(402, 874), 3.0),
    ]) {
      for (final lang in ['en', 'sv', 'fr']) {
        testWidgets('$size text $text $lang', (tester) async {
          L10n.use(lang);
          final stand = SpotStand(tester);
          await stand.open(
            size: size,
            padding: const FakeViewPadding(top: 20),
            text: text,
            locale: Locale(lang),
            entrances: true,
            destination: long,
            payment: const SetPickupPayment(
              brand: 'visa',
              name: 'Mastercard Företag •••• 4242',
              detail: '',
            ),
          );
          await up(stand);
          expect(tester.takeException(), isNull);
          for (final row in [
            'destination',
            'bags-row',
            'pay-row',
            'trip-row',
          ]) {
            expect(_key(row), findsOneWidget);
            final box = tester.getRect(_key(row));
            for (final e in _in(row, find.byType(RichText)).evaluate()) {
              final words = tester.renderObject<RenderBox>(
                find.byWidget(e.widget),
              );
              final at = words.localToGlobal(Offset.zero) & words.size;
              expect(at.left, greaterThanOrEqualTo(31.9), reason: '$row $at');
              expect(at.right, lessThanOrEqualTo(size.width - 31.9));
              expect(at.top, greaterThanOrEqualTo(box.top - .1));
              expect(at.bottom, lessThanOrEqualTo(box.bottom + .1));
              expect((e.widget as RichText).maxLines, isNull);
            }
          }
          if (size.width == 320 && text == 1) {
            final value = tester.getRect(
              _in(
                'destination',
                find.text('Stora Badhusgatan och Lilla Nygatan 118 B'),
              ),
            );
            // "Destination" leaves less room in French.
            expect(value.height, closeTo(lang == 'fr' ? 60 : 40, 1));
            expect(value.right, closeTo(320 - 32, .1));
          }
          await stand.close();
        });
      }
    }
  });
}

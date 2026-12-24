import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import '../screenshots/real_font_assets.dart';

const _shots = String.fromEnvironment('LOST_ITEM_SHOTS');

/// Order 12:38 (Lost or found item, ride first): the topic line, the ride
/// list and the message with the ride above it, at 320 and 402 wide, text
/// 1.0 to 3.12, in en, sv and fr, with the real letters: nothing runs out of
/// its place (no overflow stripes, no error).
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(serveTestFontAssets);
  tearDown(() => L10n.use('en'));

  final ride = SupportRide(
    id: 'ondemand-trp_1',
    title: 'Till Kungliga Tekniska högskolan, Valhallavägen',
    when: DateTime(2026, 12, 23, 22, 32),
    price: 254,
    image: 'assets/images/rides/movera.webp',
  );

  for (final size in const [Size(320, 568), Size(402, 874)]) {
    for (final text in const [1.0, 1.5, 2.0, 3.12]) {
      for (final lang in const ['en', 'sv', 'fr']) {
        final at = '${size.width.toInt()} text $text $lang';
        testWidgets('lost item: topic, ride list, message, $at', (t) async {
          L10n.use(lang);
          t.view.physicalSize = size * 2;
          t.view.devicePixelRatio = 2;
          addTearDown(t.view.reset);
          t.platformDispatcher.textScaleFactorTestValue = text;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          Future<void> shot(String name) async {
            if (_shots.isEmpty || text == 1.5) return;
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(
                '$_shots/$name-$lang-${size.width.toInt()}'
                '-t$text.png',
              ),
            );
          }

          await t.pumpWidget(
            MaterialApp(
              theme: ThemeData(fontFamily: 'Inter'),
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: ListView(
                  children: [
                    SupportTopicLines(
                      load: () async => ['lost_item', 'payment'],
                      loadRides: () async => [ride],
                    ),
                  ],
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await shot('1-topic');
          await t.tap(find.byKey(const ValueKey('support-topic-lost_item')));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.byType(SelectSupportRide), findsOneWidget);
          await shot('2-rides');
          await t.tap(find.text(ride.title).first);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.byType(SupportChat), findsOneWidget);
          await shot('3-message');
        });
      }
    }
  }

  testWidgets('a door without a ride offers the ride list', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: SupportChat(
          contact: SupportContact(email: ''),
          topic: 'lost_item',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-message-field')), findsNothing);
    expect(find.text(L10n.current.supportChooseRide), findsOneWidget);
  });
}

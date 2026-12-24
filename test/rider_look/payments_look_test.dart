import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/history/presentation/rides_empty_look.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart';
import 'package:movera_rider/features/payments/presentation/wallet_agreement_sheet.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';
import 'plain_drawings.dart';

/// The approved look of the payment sheets and of the blocked account, one
/// picture per page, language, large text and narrow phone, on an iPhone
/// with its island (59) and home line (34).
const _agreement =
    'By paying with Apple Pay you allow Movera to charge it later for this '
    'ride: a new hold if a booked ride waits longer than the hold lasts, '
    'extra costs of the ride, and any amount you still owe after a ride, '
    'also when you are not in the app.';

const _map = Color(0xFFE9E7E2);

typedef _Case = ({String name, Locale locale, double width, double scale});

const _cases = <_Case>[
  (name: 'en', locale: Locale('en'), width: 402, scale: 1),
  (name: 'sv', locale: Locale('sv'), width: 402, scale: 1),
  (name: 'fr', locale: Locale('fr'), width: 402, scale: 1),
  (name: 'large_text', locale: Locale('en'), width: 402, scale: 2),
  (name: '320', locale: Locale('en'), width: 320, scale: 1),
];

final _shot = GlobalKey();

String _title(String page) => switch (page) {
  'confirming' => L10n.current.confirmingYourRide,
  'declined' => L10n.current.declinedTitle,
  'agreement' => L10n.current.walletAgreementTitle,
  'blocked' => L10n.current.accountBlockedTitle,
  'no_upcoming' => L10n.current.noUpcomingRides,
  'no_completed' => L10n.current.noCompletedRides,
  'no_cancelled' => L10n.current.noCancelledRides,
  _ => L10n.current.accountPausedTitle,
};

const _sheets = {
  'confirming': ValueKey('confirming-ride-sheet'),
  'declined': ValueKey('declined-sheet'),
  'agreement': ValueKey('wallet-agreement-sheet'),
};

/// The sheets' heights before the new look: they stay.
const _heights = <String, double>{
  'confirming en': 228.4,
  'confirming sv': 228.4,
  'confirming fr': 228.4,
  'confirming 320': 228.4,
  'declined en': 357,
  'declined sv': 329,
  'declined fr': 380,
  'declined 320': 380,
  'agreement en': 310,
  'agreement sv': 310,
  'agreement fr': 310,
  'agreement 320': 333,
};

Future<void> _pump(WidgetTester tester, _Case c, Widget page) async {
  phone(tester, width: c.width);
  // The app's words come from its own language, not from the page's locale.
  L10n.use(c.locale.languageCode);
  addTearDown(() => L10n.use('en'));
  await precachePlainDrawings(tester);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: moveraTheme(),
        locale: c.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(top: 59, bottom: 34),
            textScaler: TextScaler.linear(c.scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _underTop(Widget list) => Scaffold(
  backgroundColor: Colors.white,
  body: Padding(padding: const EdgeInsets.only(top: 220), child: list),
);

Widget _overMap(Widget sheet, {bool dim = true}) => Scaffold(
  backgroundColor: _map,
  body: Stack(
    children: [
      if (dim)
        const Positioned.fill(child: ColoredBox(color: Color(0x73111111))),
      Align(alignment: Alignment.bottomCenter, child: sheet),
    ],
  ),
);

/// The colours at the left edge at y = 0, 20 and 58: under the clock.
Future<List<Color>> _top(WidgetTester tester) async {
  final box =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await box.toImage();
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    return [
      for (final y in [0, 20, 58])
        () {
          final at = (y * image.width + 4) * 4;
          return Color.fromARGB(
            bytes.getUint8(at + 3),
            bytes.getUint8(at),
            bytes.getUint8(at + 1),
            bytes.getUint8(at + 2),
          );
        }(),
    ];
  }))!;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  Future<void> agreementSheet(WidgetTester tester, _Case c) async {
    await _pump(tester, c, const Scaffold(backgroundColor: _map));
    WalletAgreementSheet.show(
      tester.element(find.byType(Scaffold)),
      const WalletAgreement(version: 1, text: _agreement, accepted: false),
    );
    await tester.pumpAndSettle();
  }

  Future<void> account(
    WidgetTester tester,
    _Case c, {
    required bool paused,
  }) async {
    const words = {'sv': 'x', 'en': 'x', 'fr': 'x'};
    const document = {'title': words, 'text': words};
    SharedPreferences.setMockInitialValues({
      PrefsLegalStore.textsKey('SE'): jsonEncode({
        'country': 'SE',
        'version': 1,
        'terms': document,
        'privacy': document,
        'company': {
          'supportEmail': 'help@example.com',
          'supportPhone': '+46 10 000 00 00',
        },
      }),
    });
    await tester.runAsync(() => AppScope.instance.legal.load());
    await _pump(
      tester,
      c,
      AccountStatusScreen(
        moderation: RiderModeration.fromJson({
          'level': paused ? 'paused' : 'banned',
          'reason': 'Repeated cancellations',
          if (paused) 'until': '2027-01-10T12:00:00',
        }),
        onContactSupport: () {},
        onSignOut: () {},
      ),
    );
  }

  final pages = <String, Future<void> Function(WidgetTester, _Case)>{
    'confirming': (tester, c) =>
        _pump(tester, c, _overMap(const ConfirmingRideSheet(), dim: false)),
    'declined': (tester, c) => _pump(
      tester,
      c,
      _overMap(DeclinedSheet(card: 'Visa •••• 9890', onChoice: (_) {})),
    ),
    'agreement': agreementSheet,
    'blocked': (tester, c) => account(tester, c, paused: false),
    'paused': (tester, c) => account(tester, c, paused: true),
    // Only the empty lists: the top of the Rides page is another page's test.
    'no_upcoming': (tester, c) => _pump(
      tester,
      c,
      _underTop(RidesUpcomingEmpty(onHow: () {}, onSchedule: () {})),
    ),
    'no_completed': (tester, c) => _pump(
      tester,
      c,
      _underTop(Center(child: RidesPastEmpty(completed: true, onBook: () {}))),
    ),
    'no_cancelled': (tester, c) => _pump(
      tester,
      c,
      _underTop(Center(child: RidesPastEmpty(completed: false, onBook: () {}))),
    ),
  };

  for (final MapEntry(key: page, value: open) in pages.entries) {
    for (final c in _cases) {
      testWidgets('picture: $page, ${c.name}', (tester) async {
        await open(tester, c);
        expect(tester.takeException(), isNull);
        expect(find.text(_title(page)), findsOneWidget);
        final height = _heights['$page ${c.name}'];
        if (height != null) {
          expect(
            tester.getSize(find.byKey(_sheets[page]!)).height,
            moreOrLessEquals(height, epsilon: .1),
            reason: 'the sheet keeps its size',
          );
        }
        await expectLater(
          find.byKey(_shot),
          matchesGoldenFile('goldens/${page}_${c.name}.png'),
        );
      });
    }

    testWidgets('no blue at the iPhone top: $page', (tester) async {
      await open(tester, _cases.first);
      final colors = await _top(tester);
      // One flat colour: the map, the dimmed map or white, never the blue.
      expect(colors.toSet(), hasLength(1));
      final top = colors.first;
      expect(top.b, lessThanOrEqualTo(top.r), reason: '$top');
      if (!_sheets.containsKey(page)) expect(top, Colors.white);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'look_page.dart';

/// The Account style on Select ride, How can we help you and the refund page
/// (owner, 2026-12-24).
SupportRide _ride(int day, {bool cancelled = false}) => SupportRide(
  title: cancelled ? 'To Slussen' : 'To Odenplan',
  when: DateTime(2026, 12, day, 14, 5),
  price: 249,
  image: '',
  cancelled: cancelled,
);

/// What the server sends: only these choices are drawn.
Widget _refund(List<String> choices, {String currency = 'SEK'}) =>
    RefundChoicePage(
      refund: RiderRefund.fromWire({
        'refundId': 'rfd_1',
        'tripId': 'trp_1',
        'amount': {'amountMinor': 12550, 'currency': currency},
        'reason': 'Driver took a long way',
        'status': 'done',
        'destination': null,
        'payoutStatus': null,
        'createdAt': '2026-11-14T10:00:00Z',
        'choices': choices,
      })!,
      repository: RiderRefundsRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient((_) async => http.Response('{}', 500)),
        ),
      ),
    );

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _pick(WidgetTester tester, String choice) async {
  await tester.ensureVisible(_key('refund-choice-$choice'));
  await tester.tap(_key('refund-choice-$choice'));
  await tester.pumpAndSettle();
}

final _pages = <String, Future<void> Function(WidgetTester, LookCase)>{
  'help': (tester, c) => pumpLook(tester, c, const HowCanWeHelp()),
  'select_ride': (tester, c) => pumpLook(
    tester,
    c,
    SelectSupportRide(
      loadRides: () async => [_ride(20), _ride(18, cancelled: true)],
    ),
  ),
  'select_ride_empty': (tester, c) =>
      pumpLook(tester, c, SelectSupportRide(loadRides: () async => const [])),
  'refund': (tester, c) =>
      pumpLook(tester, c, _refund(const ['wallet', 'swish', 'bank'])),
  'refund_wallet': (tester, c) async {
    await pumpLook(tester, c, _refund(const ['wallet', 'bank']));
    await _pick(tester, 'wallet');
  },
  'refund_bank': (tester, c) async {
    await pumpLook(tester, c, _refund(const ['wallet', 'bank']));
    await _pick(tester, 'bank');
  },
  'refund_fields_wrong': (tester, c) async {
    await pumpLook(tester, c, _refund(const ['wallet', 'swish', 'bank']));
    await _pick(tester, 'swish');
    await tester.tap(_key('refund-choice-send'));
    await tester.pumpAndSettle();
  },
  'refund_failed': (tester, c) async {
    await pumpLook(tester, c, _refund(const ['wallet', 'bank']));
    await _pick(tester, 'wallet');
    await tester.tap(_key('refund-choice-send'));
    await tester.pumpAndSettle();
  },
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: page, value: open) in _pages.entries) {
    for (final c in lookCases) {
      testWidgets('picture: $page, ${c.name}', (tester) async {
        await open(tester, c);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(lookShot),
          matchesGoldenFile('goldens/style_${page}_${c.name}.png'),
        );
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('the three pages are blue up to the iPhone edge', (tester) async {
    for (final page in ['select_ride_empty', 'help', 'refund']) {
      await _pages[page]!(tester, lookCases.first);
      final [edge, _, below] = await topColors(tester);
      expect(edge, RiderLook.sky, reason: page);
      expect(below.b, greaterThan(below.r), reason: '$page $below');
    }
  });

  testWidgets('the rides slide under the top; the title stays', (tester) async {
    await pumpLook(
      tester,
      lookCases.first,
      SelectSupportRide(
        loadRides: () async => [for (var d = 1; d < 25; d++) _ride(d)],
      ),
    );
    final title = find.text(L10n.current.supportSelectARide);
    final before = tester.getTopLeft(title);
    // Owner 2026-12-25: the days are chosen at the top; no month titles.
    final month = find.text(L10n.current.date);
    expect(tester.getTopLeft(month).dy, greaterThan(119));
    await tester.drag(find.byType(ListView), const Offset(0, -60));
    await tester.pump();
    expect(tester.getTopLeft(month).dy, lessThan(119));
    expect(tester.getTopLeft(title), before);
  });

  testWidgets('the refund page draws the choices of the server, no other', (
    tester,
  ) async {
    for (final choices in [
      ['wallet', 'bank'],
      ['wallet', 'swish', 'bank'],
      ['wallet'],
    ]) {
      await pumpLook(tester, lookCases.first, _refund(choices));
      for (final wire in ['wallet', 'swish', 'bank', 'card']) {
        expect(
          _key('refund-choice-$wire'),
          choices.contains(wire) ? findsOneWidget : findsNothing,
          reason: '$choices $wire',
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

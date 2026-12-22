import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// M25 step 1 (proof only): with today's real server answer for a card
/// refund (status done, destination card, no cardRefund), does the screen
/// that Wallet & Payments shows (wallet.dart: WalletScreen, embedded) draw
/// the old blue box "A card refund goes back to the card; nothing to
/// choose."? No: WalletScreen draws the Payments tab (WalletPaymentsTab),
/// which takes the card refunds itself (C8). The refund card without a
/// host (wallet_screen.dart, OldPaymentsTab) is mounted nowhere.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  /// GET /rider/refunds as the server answers today: no `cardRefund`.
  Map<String, Object?> today({
    String id = 'rfd_1',
    String? destination = 'card',
    List<String>? choices,
  }) => {
    'refundId': id,
    'tripId': 'trp_1',
    'amount': {'amountMinor': 300, 'currency': 'SEK'},
    'reason': 'x',
    'status': 'done',
    'destination': destination,
    'payoutStatus': null,
    'createdAt': DateTime.now()
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String(),
    'choices': ?choices,
  };

  RiderRefundsRepository serving(List<Map<String, Object?>> items) =>
      RiderRefundsRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'items': items, 'nextCursor': null}),
              200,
            ),
          ),
        ),
      );

  Future<void> show(WidgetTester t, String language) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    L10n.use(language);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: moveraTheme(),
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WalletScreen(
          embedded: true,
          flags: FeatureFlags.release,
          refunds: serving([
            today(),
            today(
              id: 'rfd_waits',
              destination: null,
              choices: ['wallet', 'swish', 'bank'],
            ),
          ]),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder keyStarting(String start) => find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith(start),
  );

  for (final language in const ['sv', 'en', 'fr']) {
    testWidgets('$language: no old blue box on the screen Wallet & Payments '
        'shows; the waiting refund keeps its box', (t) async {
      await show(t, language);
      expect(find.text(L10n.current.refundToCard), findsNothing);
      expect(keyStarting('refund-card-'), findsNothing);
      expect(
        find.byKey(const ValueKey('refund-waiting-rfd_waits')),
        findsOneWidget,
      );
      // The one refund card on it is the Payments tab's, with a host.
      final cards = t.widgetList<RefundsWaitingCard>(
        find.byType(RefundsWaitingCard),
      );
      expect(cards, hasLength(1));
      expect(cards.single.onCardRefunds, isNotNull);
      expect(find.byType(OldPaymentsTab), findsNothing);
      if (language == 'sv') {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../../docs/pictures/owner-2026-12-22/'
            'm25-wallet-screen-card-refund-sv.png',
          ),
        );
      }
    });
  }

  testWidgets('both tabs of Wallet & Payments: no refund card without a host', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final tab in const [0, 1]) {
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WalletAndPaymentsScreen(key: UniqueKey(), initialTab: tab),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(OldPaymentsTab, skipOffstage: false), findsNothing);
      for (final card in t.widgetList<RefundsWaitingCard>(
        find.byType(RefundsWaitingCard, skipOffstage: false),
      )) {
        expect(card.onCardRefunds, isNotNull, reason: 'tab $tab');
      }
    }
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What the sheet did.
class CancelLookLog {
  final did = <String>[];
  final reason = ValueNotifier<String?>(null);
  CancelOutcome? outcome;
}

/// Opens the real cancel sheet over a grey page, as the app opens it.
Future<CancelLookLog> openCancelLook(
  WidgetTester t, {
  String lang = 'en',
  Size size = const Size(402, 874),
  double dpr = 1,
  double text = 1,
  bool offer = true,
  bool free = true,
  String? feeNote,
  bool changes = true,
  CancelPhase? after,
  Iterable<String>? published,
  Future<bool> Function()? commit,
  GlobalKey? shot,
}) async {
  t.view
    ..physicalSize = size * dpr
    ..devicePixelRatio = dpr
    ..padding = FakeViewPadding(top: 47 * dpr, bottom: 34 * dpr)
    ..viewPadding = FakeViewPadding(top: 47 * dpr, bottom: 34 * dpr);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  L10n.use(lang);
  addTearDown(() => L10n.use('en'));
  final log = CancelLookLog();
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    RepaintBoundary(
      key: shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          key: ValueKey('cancel-look-page'),
          backgroundColor: Color(0xFFD0D3D6),
        ),
      ),
    ),
  );
  final context = nav.currentContext!;
  if (after != null) {
    showCancelReasonSheet(
      context,
      phase: after,
      offerDestinationChange: changes,
      offerPickupAdjust: changes,
      subtitle: after == CancelPhase.matched
          ? L10n.current.cancelBodyMatched
          : null,
      note: feeNote,
    ).then((o) => log.outcome = o).ignore();
  } else {
    showCancelSearchSheet(
      context,
      takingLonger: true,
      free: free,
      feeNote: feeNote,
      reasonOut: log.reason,
      publishedReasons: published,
      onAdjustPickup: changes ? () => log.did.add('pickup') : null,
      onChangeDestination: changes ? () => log.did.add('address') : null,
      upgradeCard: offer
          ? Builder(
              builder: (sheet) => UpgradeCountdownCard(
                quote: UpgradeQuote(
                  kind: 'category',
                  fromCategoryId: 'economy',
                  toCategoryId: 'priority',
                  upgradeQuoteId: 'q',
                  fare: const Money(19800, 'SEK'),
                  difference: const Money(4500, 'SEK'),
                  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
                ),
                categoryName: 'Priority',
                showCountdown: false,
                onSwitch: () {
                  Navigator.pop(sheet, false);
                  log.did.add('switch');
                },
              ),
            )
          : null,
      commit: () async {
        log.did.add('cancel');
        return commit == null ? true : await commit();
      },
    ).ignore();
  }
  await t.pump();
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  return log;
}

Finder cancelTile(String code) => find.byKey(ValueKey('cancel-reason-$code'));

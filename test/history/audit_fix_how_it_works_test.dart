import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// NAV-12: "Contact support" in the info sheet of Rides (owner 2026-12-27;
/// before: "Schedule a ride") opens Support only after the sheet has finished
/// closing, never on top of it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the support page never overlaps the closing sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reservations = ReservationController(
      store: LocalReservationRepository(storage: MemoryReservationStorage()),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RideHistory(
          reservations: reservations,
          onDemandReader: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('How history works'));
    await tester.pumpAndSettle();
    // Only the words: no title, no button (approved).
    const words = 'View your scheduled and past rides here.';
    expect(find.text(words), findsOneWidget);
    expect(find.text('Scheduled rides'), findsNothing);
    expect(find.text('Schedule a ride'), findsOneWidget); // the page's own
    final link = find.byKey(const ValueKey('rides-info-support'));
    expect(tester.getSize(link).height, greaterThanOrEqualTo(44));
    expect(
      tester.getSemantics(link),
      matchesSemantics(
        label: 'Contact support',
        isButton: true,
        hasTapAction: true,
      ),
    );

    await tester.tap(link);
    final sheet = find.text(words, skipOffstage: false);
    final support = find.byType(SupportHome, skipOffstage: false);
    var opened = false;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (support.evaluate().isEmpty) continue;
      opened = true;
      expect(sheet, findsNothing, reason: 'Support pushed over the sheet');
    }
    expect(opened, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the i is a tap area of 44 or more and has a name; the words of '
      'the sheet are whole and reachable at 320 wide in every language, also '
      'with the largest text', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final (lang, scale) in const [
      ('en', 1.0), ('sv', 1.0), ('fr', 1.0), //
      ('en', 3.12), ('sv', 3.12), ('fr', 3.12),
    ]) {
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey((lang, scale)),
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: RideHistory(
            reservations: ReservationController(
              store: LocalReservationRepository(
                storage: MemoryReservationStorage(),
              ),
            ),
            onDemandReader: () async => const [],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byTooltip(L10n.current.historyHow), findsOneWidget);
      final i = find.ancestor(
        of: find.byKey(const ValueKey('rides-info-badge')),
        matching: find.byType(IconButton),
      );
      expect(t.getSize(i).height, greaterThanOrEqualTo(44));
      expect(t.getSize(i).width, greaterThanOrEqualTo(44));
      // 21 from its middle: still the button.
      await t.tapAt(t.getCenter(i) + const Offset(-21, 0));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: lang);
      for (final f in [
        find.text(L10n.current.ridesInfoText),
        find.text('${L10n.current.ridesInfoHelp} '),
        find.text(L10n.current.startContactSupport),
      ]) {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        final r = t.getRect(f);
        expect(r.left, greaterThanOrEqualTo(18), reason: lang);
        expect(r.right, lessThanOrEqualTo(302), reason: lang);
        expect(r.bottom, lessThanOrEqualTo(568), reason: lang);
      }
      expect(
        t
            .widget<Text>(find.text(L10n.current.startContactSupport))
            .style!
            .color,
        RiderLook.blueText,
      );
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 5));
    }
  });
}

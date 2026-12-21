import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payment_screen_fakes.dart';

/// Payment screens D-2, Fable faults 1 + 2 (2026-12-17): the "Payment" sheet
/// opened from the RIDE shows the ride's current method, lists only what the
/// ride can select (its trip zone, flags, cards), answers nothing on a plain
/// close, and every selectable row really becomes the ride's method.
RideSelectionController _ride({
  List<String> zoneMethods = const ['cash', 'card', 'apple_pay'],
  List<SavedCard> cards = const [visa],
}) {
  final store = MemorySavedCardsStore(cards);
  final selection = RideSelectionController(
    flags: const FeatureFlags(),
    savedCards: SavedCardsController(store: store),
  );
  // W3: the phone's wallet is set up (zone key came).
  selection.platformPayReady = true;
  selection.setZonePaymentMethods(zoneMethods);
  return selection;
}

/// The ride host exactly as select_ride_pickers.dart wires it, with fakes for
/// the profile default.
PaymentScreenController _sheetFor(
  RideSelectionController ride,
  FakeDefaults server, {
  TargetPlatform platform = TargetPlatform.iOS,
}) => PaymentScreenController(
  defaults: ProfilePaymentDefaultController(
    repository: server,
    legacy: MemoryDefaultPaymentStore('cash'),
    offer: (m) async => MethodOffer.available,
    cards: () async => const [visa],
    platform: () => platform,
    clock: () => paymentNow,
  ),
  cards: SavedCardsController(store: MemorySavedCardsStore(const [visa])),
  offer: (m) async => MethodOffer.available,
  shownBalance: () async => null,
  loadBusiness: () async => false,
  saveBusiness: (_) async {},
  platform: () => platform,
  clock: () => paymentNow,
  ride: () => rideMethodsOf(ride),
);

Future<String?> _openAndClose(
  WidgetTester tester,
  PaymentScreenController controller, {
  Future<void> Function()? before,
}) async {
  String? answer = 'unset';
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => answer = await PaymentScreenPage.open(
              context,
              controller: controller,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await before?.call();
  await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
  await tester.pumpAndSettle();
  return answer;
}

/// What _showPaymentPicker does with the answer.
void _apply(RideSelectionController ride, String? brand) {
  if (brand == null) return;
  final index = ride.payments().indexWhere((p) => p.brand == brand);
  if (index >= 0) ride.selectPayment(index);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'fault 1: the ride\'s method is checked (not the profile default); X answers null; ride unchanged',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final ride = _ride();
        addTearDown(ride.dispose);
        ride.selectPaymentByBrand('cash');
        final server = FakeDefaults(
          const ProfilePaymentDefaults(
            personal: PaymentDefault(method: 'apple_pay'),
          ),
        );
        final c = _sheetFor(ride, server);
        final answer = await _openAndClose(
          tester,
          c,
          before: () async {
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('payment-row-cash')),
                matching: find.byKey(const ValueKey('payment-row-selected')),
              ),
              findsOneWidget,
            );
          },
        );
        expect(answer, isNull);
        _apply(ride, answer);
        expect(ride.selectedPaymentItem()?.brand, 'cash');
        expect(server.saves, isEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'fault 1, refused flow: Apple Pay refused → cash → sheet → X → ride stays cash (no second refusal)',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final ride = _ride();
        addTearDown(ride.dispose);
        ride.selectPaymentByBrand('apple');
        // _paymentMethodRefused: the box, then cash, then the sheet.
        ride.selectPaymentByBrand('cash');
        final server = FakeDefaults(
          const ProfilePaymentDefaults(
            personal: PaymentDefault(method: 'apple_pay'),
          ),
        );
        final answer = await _openAndClose(tester, _sheetFor(ride, server));
        _apply(ride, answer);
        expect(ride.selectedPaymentItem()?.brand, 'cash');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('fault 1: tap Apple Pay → X → answers apple, one save', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final ride = _ride();
      addTearDown(ride.dispose);
      ride.selectPaymentByBrand('cash');
      final server = FakeDefaults();
      final answer = await _openAndClose(
        tester,
        _sheetFor(ride, server),
        before: () async {
          await tester.tap(find.byKey(const ValueKey('payment-row-apple')));
          await tester.pumpAndSettle();
        },
      );
      expect(answer, 'apple');
      expect(server.saves, ['personal apple']);
      _apply(ride, answer);
      expect(ride.selectedPaymentItem()?.brand, 'apple');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (name, platform, zone) in [
    (
      'iPhone, cash + card + Apple Pay',
      TargetPlatform.iOS,
      const ['cash', 'card', 'apple_pay'],
    ),
    (
      'Android, a zone that lists google_pay',
      TargetPlatform.android,
      const ['cash', 'card', 'google_pay', 'apple_pay'],
    ),
    (
      'trip zone with cash only (phone zone has more)',
      TargetPlatform.iOS,
      const ['cash'],
    ),
  ]) {
    testWidgets(
      'fault 2 invariant ($name): every selectable row, tapped then X, IS the ride\'s method',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          final ride = _ride(zoneMethods: zone);
          addTearDown(ride.dispose);
          final selectable = [for (final p in ride.payments()) p.brand];
          final c = _sheetFor(ride, FakeDefaults(), platform: platform);
          await c.load();
          final rows = [
            for (final r in c.rows)
              if (r.selectable) r.value.brand,
          ];
          // Nothing listed that the ride cannot select.
          expect(
            rows.toSet().difference(selectable.toSet()),
            isEmpty,
            reason: '$rows vs $selectable',
          );
          for (final brand in rows) {
            ride.selectPaymentByBrand('cash');
            final answer = await _openAndClose(
              tester,
              _sheetFor(ride, FakeDefaults(), platform: platform),
              before: () async {
                await tester.tap(find.byKey(ValueKey('payment-row-$brand')));
                await tester.pumpAndSettle();
              },
            );
            _apply(ride, answer);
            expect(ride.selectedPaymentItem()?.brand, brand, reason: brand);
          }
          if (platform == TargetPlatform.android) {
            // W3: Google Pay is a ride method on Android; listed only
            // when the ride can select it (never checked-but-dropped).
            expect(
              rows.contains('google_pay'),
              selectable.contains('google_pay'),
              reason: 'never checked-but-dropped',
            );
          }
          if (zone.length == 1) expect(rows, ['cash']);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  for (final (name, zone, expected) in [
    ('the ride cannot use it: the ride\'s method stays', const ['cash'], null),
    (
      'the ride can use it: it is checked and answered',
      const ['cash', 'card', 'apple_pay'],
      'apple',
    ),
  ]) {
    testWidgets(
      'carry-over: after Switch, the other profile\'s default ($name)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          final ride = _ride(zoneMethods: zone);
          addTearDown(ride.dispose);
          ride.selectPaymentByBrand('cash');
          final server = FakeDefaults(
            const ProfilePaymentDefaults(
              personal: PaymentDefault(method: 'cash'),
              business: PaymentDefault(method: 'apple_pay'),
            ),
          );
          final c = _sheetFor(ride, server);
          final answer = await _openAndClose(
            tester,
            c,
            before: () async {
              await tester.tap(find.byKey(const ValueKey('paying-as-switch')));
              await tester.pumpAndSettle();
              final checked = expected ?? 'cash';
              expect(
                find.descendant(
                  of: find.byKey(ValueKey('payment-row-$checked')),
                  matching: find.byKey(const ValueKey('payment-row-selected')),
                ),
                findsOneWidget,
              );
            },
          );
          expect(answer, expected);
          _apply(ride, answer);
          expect(ride.selectedPaymentItem()?.brand, expected ?? 'cash');
          expect(server.saves, isEmpty);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}

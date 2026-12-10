// NEW-CATEGORIES R-5 (Rules plan/NEWCAT-STEPS-S1.md sections E, F, G, I.5):
// the 7 new rows (Wheelchair, Booster seat = child_seat, Pet, Premium
// Electric, Women for women, Courier, Transport) draw their v38 car photo;
// Booster seat, Pet and Premium Electric get the small BLACK v39 sign at the
// top right of the car (mockup v36-full-new-rows) with a spoken label in
// the rider's language. Wheelchair, Women, Courier and Transport photos tell
// the type themselves: nothing beside them. An unknown key never crashes
// and draws the neutral car.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _dir = 'assets/images/rides/v38';
const _signs = 'assets/images/rides/v39';

/// The new keys and their v38 photo (COMBINED-TEST: Transport's photo
/// without its empty margin, drawn at the Movera car's size).
const _photos = {
  'wheelchair': '$_dir/car_wheelchair.webp',
  'child_seat': '$_dir/car_economy.webp',
  'pet': '$_dir/car_economy.webp',
  'premium_electric': '$_dir/car_premium.webp',
  'women_for_women': '$_dir/car_women.webp',
  'courier': '$_dir/car_courier.webp',
  'transport': '$_dir/car_transport_fit.webp',
};

Future<void> _pump(WidgetTester tester, String id, {String? glyph}) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: RidePicture(rideId: id, glyph: glyph),
          ),
        ),
      ),
    );

void main() {
  tearDown(() => L10n.use('en'));

  group('ride_picture_new_keys', () {
    for (final entry in _photos.entries) {
      testWidgets('${entry.key}: its v38 photo', (tester) async {
        await _pump(tester, entry.key);
        expect(
          find.byKey(ValueKey('ride-picture-${entry.value}')),
          findsOneWidget,
        );
        expect(RidePicture.v38AssetFor(entry.key), entry.value);
      });
    }

    test('signs by key: seat, paw, bolt; photo-only rows plain', () {
      expect(RidePicture.extraFor('child_seat', 'child'), RideExtra.babySeat);
      expect(RidePicture.extraFor('pet', 'pets'), RideExtra.paw);
      expect(RidePicture.extraFor('premium_electric', 'bolt'), RideExtra.bolt);
      // The server may send any glyph: the photo already tells the type.
      for (final id in [
        'wheelchair',
        'women_for_women',
        'courier',
        'transport',
      ]) {
        for (final glyph in [null, 'wheelchair', 'person', 'parcel', 'van']) {
          expect(
            RidePicture.extraFor(id, glyph),
            RideExtra.none,
            reason: '$id / $glyph',
          );
        }
      }
    });

    const signFiles = {
      'child_seat': ('sign_seat', 'Booster seat for children'),
      'pet': ('sign_paw', 'Pets welcome'),
      'premium_electric': ('sign_bolt', 'Electric car'),
    };
    for (final entry in signFiles.entries) {
      testWidgets('${entry.key}: black ${entry.value.$1} sign top right, '
          'spoken "${entry.value.$2}"', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, entry.key);
        final sign = find.byKey(
          ValueKey('ride-sign-$_signs/${entry.value.$1}.png'),
        );
        expect(sign, findsOneWidget);
        final car = tester.getRect(
          find.byKey(ValueKey('ride-picture-${_photos[entry.key]}')),
        );
        final rect = tester.getRect(sign);
        // Top right of the car (v36): right half, upper half.
        expect(rect.center.dx, greaterThan(car.center.dx));
        expect(rect.center.dy, lessThan(car.center.dy));
        expect(find.bySemanticsLabel(entry.value.$2), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('spoken sign labels follow the language', (tester) async {
      final handle = tester.ensureSemantics();
      L10n.use('sv');
      await _pump(tester, 'pet');
      expect(
        find.bySemanticsLabel(L10n.current.rideSignPawLabel),
        findsOneWidget,
      );
      expect(L10n.current.rideSignPawLabel, isNot('Pets welcome'));
      handle.dispose();
    });

    testWidgets('unknown key: the neutral car, no sign, no crash', (
      tester,
    ) async {
      await _pump(tester, 'brand_new_row', glyph: 'no_such_glyph');
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('ride-picture-$_dir/car_economy.webp')),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key! as ValueKey).value}'.startsWith('ride-sign-'),
        ),
        findsNothing,
      );
    });
  });
}

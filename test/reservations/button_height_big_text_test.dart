// D15 (checker H, rider support train): "Contact support" under the blocked
// note cut its label at text size 2.0 and 3.12, because the three reservation
// buttons had a fixed height of 54. Now 54 is the smallest height: a bigger
// text makes the button taller, and at 1.0 it looks exactly as before.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/reservations/presentation/paused_booking_note.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/l10n/l10n.dart';

Widget _app(Widget child, {double scale = 1}) => MediaQuery(
  data: MediaQueryData(
    size: const Size(390, 844),
    textScaler: TextScaler.linear(scale),
  ),
  child: MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  ),
);

/// The label of [button] is shown whole: its box is as high as the text
/// needs at its width, and it lies inside the button.
void _expectWholeLabel(WidgetTester tester, Finder button) {
  final label = find.descendant(of: button, matching: find.byType(RichText));
  expect(label, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(label);
  final needed = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
  expect(
    paragraph.size.height,
    greaterThanOrEqualTo(needed - 0.5),
    reason: 'label cut: ${paragraph.size.height} < $needed',
  );
  final box = tester.getRect(button);
  final text = tester.getRect(label);
  expect(text.top, greaterThanOrEqualTo(box.top - 0.5));
  expect(text.bottom, lessThanOrEqualTo(box.bottom + 0.5));
}

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final buttons = <String, Widget>{
    'ghost (Contact support)': ReservationGhostButton(
      label: 'Contact support',
      onTap: () {},
    ),
    'fill': ReservationFillButton(label: 'Book this ride again', onTap: () {}),
    'edit': ReservationEditButton(onTap: () {}),
  };
  final types = <String, Type>{
    'ghost (Contact support)': ReservationGhostButton,
    'fill': ReservationFillButton,
    'edit': ReservationEditButton,
  };

  for (final name in buttons.keys) {
    for (final scale in [2.0, 3.12]) {
      testWidgets('$name at text size $scale: the label is whole', (
        tester,
      ) async {
        await _phone(tester);
        await tester.pumpWidget(_app(buttons[name]!, scale: scale));
        await tester.pump();
        expect(tester.takeException(), isNull);
        _expectWholeLabel(tester, find.byType(types[name]!));
      });
    }

    testWidgets('$name at text size 1.0: exactly 54 high, full width', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_app(buttons[name]!));
      await tester.pump();
      final size = tester.getSize(find.byType(types[name]!));
      expect(size.height, 54);
      expect(size.width, 390 - 40);
      _expectWholeLabel(tester, find.byType(types[name]!));
    });
  }

  for (final scale in [2.0, 3.12]) {
    testWidgets('the blocked note at text size $scale: Contact support whole', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_app(const PausedBookingNote(), scale: scale));
      await tester.pump();
      expect(tester.takeException(), isNull);
      _expectWholeLabel(tester, find.byType(ReservationGhostButton));
    });
  }
}

// c4 Ride details (approved mock-up 2026-12-18, c4-ridedetails-en/sv.png):
// colours, sizes and weights, the new rows (Payment, Faster pickup), the
// kept items (stops, guest line, Move pickup, notes, on-board label,
// allowCancel false) and no overflow in en / sv / fr at 320, 375, 430 px
// and text scale 1.3.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details/ride_details_style.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';

Widget _app(
  Widget child, {
  String lang = 'en',
  double width = 390,
  double scale = 1,
}) => MediaQuery(
  data: MediaQueryData(
    size: Size(width, 844),
    textScaler: TextScaler.linear(scale),
  ),
  child: MaterialApp(
    locale: Locale(lang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Align(alignment: Alignment.bottomCenter, child: child),
    ),
  ),
);

RideDetailsSheet _sheet({
  VoidCallback? onChangePayment,
  VoidCallback? onFasterPickup,
  VoidCallback? onMovePickup,
  VoidCallback? onEditPickup,
  VoidCallback? onEditDestination,
  VoidCallback? onAddStop,
  List<RouteStop> stops = const [],
  RideNotes notes = RideNotes.empty,
  bool allowCancel = true,
  String? cancelLabel,
  ValueNotifier<String>? payment,
}) => RideDetailsSheet(
  pickupAddress: 'Klockarvägen 37',
  destinationAddress: 'Klockarvägen 37',
  stops: stops,
  rideType: 'Movera',
  price: 108,
  paymentMethod: 'cash',
  notes: notes,
  allowCancel: allowCancel,
  cancelLabel: cancelLabel,
  onCancelTrip: () {},
  onChangePayment: onChangePayment,
  onFasterPickup: onFasterPickup,
  onMovePickup: onMovePickup,
  onEditPickup: onEditPickup,
  onEditDestination: onEditDestination,
  onAddStop: onAddStop,
  paymentListenable: payment,
);

void _phone(WidgetTester t, double width) {
  t.view.physicalSize = Size(width, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

TextStyle _style(WidgetTester t, String text) =>
    t.widget<Text>(find.text(text).first).style!;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('c4 values: title, labels, values, links, buttons', (t) async {
    _phone(t, 390);
    await t.pumpWidget(
      _app(
        _sheet(
          onChangePayment: () {},
          onFasterPickup: () {},
          onEditDestination: () {},
          onAddStop: () {},
        ),
      ),
    );
    await t.pump();
    final title = _style(t, 'Ride details');
    expect(title.fontSize, 17);
    expect(title.fontWeight, FontWeight.w600);
    expect(title.color, RideDetailsStyle.ink);
    final label = _style(t, 'Price');
    expect(label.fontSize, 13);
    expect(label.fontWeight, FontWeight.w400);
    expect(label.color, const Color(0xFF8A8F94));
    final value = _style(t, 'Pay in car');
    expect(value.fontSize, 15);
    expect(value.fontWeight, FontWeight.w500);
    expect(value.color, const Color(0xFF111111));
    final edit = _style(t, 'Edit');
    expect(edit.fontSize, 13);
    expect(edit.fontWeight, FontWeight.w500);
    expect(find.text('+ Add stop'), findsOneWidget);
    expect(_style(t, 'Faster pickup').color, const Color(0xFF8A8F94));
    expect(find.text('Add money'), findsOneWidget);

    final cancel = find.byKey(const ValueKey('ride-details-cancel'));
    expect(t.getSize(cancel).height, 48);
    final cancelFill = t.widget<Material>(
      find.descendant(of: cancel, matching: find.byType(Material)).first,
    );
    expect(cancelFill.color, const Color(0xFFF1F1F1));
    expect(cancelFill.borderRadius, BorderRadius.circular(12));
    final cancelText = _style(t, 'Cancel trip');
    expect(cancelText.color, const Color(0xFFC62828));
    expect(cancelText.fontSize, 15);
    expect(cancelText.fontWeight, FontWeight.w600);

    final close = find.byKey(const ValueKey('ride-details-close-button'));
    expect(t.getSize(close).height, 48);
    expect(
      t.getRect(close).top - t.getRect(cancel).bottom,
      RideDetailsStyle.buttonGap,
    );
    final closeFill = t.widget<Material>(
      find.descendant(of: close, matching: find.byType(Material)).first,
    );
    expect(closeFill.color, const Color(0xFF111111));
    final x = t.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('ride-details-close')),
        matching: find.byType(Icon),
      ),
    );
    expect(x.color, const Color(0xFF111111));

    for (final key in [
      'ride-details-price',
      'ride-details-payment',
      'ride-details-faster-pickup',
    ]) {
      expect(
        t.getSize(find.byKey(ValueKey(key))).height,
        greaterThanOrEqualTo(48),
      );
    }
    final line = find.byKey(const ValueKey('ride-details-route-line'));
    expect(t.getSize(line).height, 30);
    // No tap circles (owner): no ink splash on the rows or buttons.
    for (final ink in t.widgetList<InkWell>(find.byType(InkWell))) {
      expect(ink.splashFactory, NoSplash.splashFactory);
    }
  });

  testWidgets('Payment row: "›" and tap only with onChangePayment; the '
      'value follows paymentListenable', (t) async {
    _phone(t, 390);
    await t.pumpWidget(_app(_sheet()));
    await t.pump();
    final row = find.byKey(const ValueKey('ride-details-payment'));
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ride-details-faster-pickup')),
      findsNothing,
    );

    var taps = 0;
    var faster = 0;
    final payment = ValueNotifier<String>('cash');
    addTearDown(payment.dispose);
    await t.pumpWidget(
      _app(
        _sheet(
          onChangePayment: () => taps++,
          onFasterPickup: () => faster++,
          payment: payment,
        ),
      ),
    );
    await t.pump();
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsOneWidget,
    );
    await t.tap(row);
    await t.tap(find.byKey(const ValueKey('ride-details-faster-pickup')));
    expect(taps, 1);
    expect(faster, 1);
    payment.value = 'card';
    await t.pump();
    expect(find.text('Pay in car'), findsNothing);
  });

  testWidgets('kept items: stops, Move pickup, notes, on-board label, '
      'Edit per editable address', (t) async {
    _phone(t, 390);
    var moved = 0;
    await t.pumpWidget(
      _app(
        _sheet(
          stops: const [
            RouteStop(address: 'Hötorget 1', latitude: 59.33, longitude: 18.06),
          ],
          onMovePickup: () => moved++,
          onEditDestination: () {},
          notes: const RideNotes(pet: true),
          cancelLabel: 'End trip here',
        ),
      ),
    );
    await t.pump();
    expect(find.byKey(const ValueKey('ride-details-stop-0')), findsOneWidget);
    expect(find.text('Stop 1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('ride-details-edit-pickup')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ride-details-edit-destination')),
      findsOneWidget,
    );
    expect(find.text('Edit'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ride-details-move-pickup')));
    expect(moved, 1);
    expect(find.text(RideNotes.labelFor('Pet')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ride-details-cancel')),
        matching: find.text('End trip here'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('ONE Edit on the drop-off line opens the route screen; '
      'route changes off: no Edit, Move pickup row stays', (t) async {
    _phone(t, 390);
    final taps = <String>[];
    await t.pumpWidget(
      _app(
        _sheet(
          onEditPickup: () => taps.add('pickup'),
          onEditDestination: () => taps.add('route'),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Edit'), findsOneWidget);
    final edit = find.byKey(const ValueKey('ride-details-edit-destination'));
    expect(
      t.getCenter(edit).dy,
      closeTo(
        t.getCenter(find.byKey(const ValueKey('ride-details-destination'))).dy,
        12,
      ),
    );
    await t.tap(edit);
    await t.pumpWidget(
      _app(
        _sheet(
          onEditPickup: () => taps.add('pickup'),
          onMovePickup: () => taps.add('move'),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Edit'), findsNothing);
    expect(
      find.byKey(const ValueKey('ride-details-edit-destination')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ride-details-edit-pickup')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ride-details-move-pickup')),
      findsOneWidget,
    );
    expect(taps, ['route']);
  });

  testWidgets('allowCancel false hides the grey button', (t) async {
    _phone(t, 390);
    await t.pumpWidget(_app(_sheet(allowCancel: false)));
    await t.pump();
    expect(find.byKey(const ValueKey('ride-details-cancel')), findsNothing);
    expect(
      find.byKey(const ValueKey('ride-details-close-button')),
      findsOneWidget,
    );
  });

  for (final lang in ['en', 'sv', 'fr']) {
    for (final width in [320.0, 375.0, 430.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('no overflow $lang ${width.toInt()} px x$scale', (t) async {
          _phone(t, width);
          L10n.use(lang);
          addTearDown(() => L10n.use('en'));
          await t.pumpWidget(
            _app(
              _sheet(
                onChangePayment: () {},
                onFasterPickup: () {},
                onEditPickup: () {},
                onEditDestination: () {},
                onAddStop: () {},
                onMovePickup: () {},
              ),
              lang: lang,
              width: width,
              scale: scale,
            ),
          );
          await t.pump();
          expect(t.takeException(), isNull);
        });
      }
    }
  }
}

// Guest booking R2/R3/R4 + #759 (a)6 (owner 2026-12-06, mockup v8):
// "For me" first in the chips row (flag on, new booking only) -> "Who is
// riding?" (Me / guest / Add someone, black radio, black Done) -> "Add
// someone" (contacts card, First, Last optional, black Add rider faded until
// valid, one short line for an invalid name) -> black "For Ali" pill.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/guest_booking/application/contact_name_picker.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

Finder _key(String k) => find.byKey(ValueKey(k));
const _black = Color(0xFF000000);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    GuestRiderDraft.instance.clear();
  });

  Future<void> pump(
    WidgetTester tester, {
    Future<bool>? guest,
    String? title,
    double width = 390,
    double scale = 1,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = Size(width * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RoutePickerPage(
          pageTitle: title,
          pickupAddress: 'Klockarvägen 37, Södertälje',
          destinationAddress: title == null ? '' : 'Slussen 1',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: 'Hemvägen 1',
          workAddress: null,
          recent: const [],
          guestBooking: guest,
          onSetFavourite: title == null ? (_) async => null : null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('R2 the pill', () {
    testWidgets('flag on, new booking: "For me" first in the row', (t) async {
      await pump(t, guest: Future.value(true));
      expect(_key('guest-pill'), findsOneWidget);
      expect(find.text('For me'), findsOneWidget);
      expect(
        t.getTopLeft(_key('guest-pill')).dx,
        lessThan(t.getTopLeft(_key('route-picker-chip-home')).dx),
      );
      expect(t.getTopLeft(_key('guest-pill')).dx, 14);
      expect(t.getSize(_key('guest-pill')).height, greaterThanOrEqualTo(44));
    });

    testWidgets('flag off or absent: no pill', (t) async {
      await pump(t, guest: Future.value(false));
      expect(_key('guest-pill'), findsNothing);
      await pump(t);
      expect(_key('guest-pill'), findsNothing);
    });

    testWidgets('(a)6 never on Change route / Adjust pickup', (t) async {
      for (final title in ['Change route', 'Adjust pickup']) {
        await pump(t, title: title);
        expect(_key('guest-pill'), findsNothing, reason: title);
      }
    });

    testWidgets('a guest: black "For Ali" pill, spoken label', (t) async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await pump(t, guest: Future.value(true));
      expect(find.text('For Ali'), findsOneWidget);
      final box =
          t
                  .widget<Container>(
                    find
                        .descendant(
                          of: _key('guest-pill'),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(box.color, _black);
      final label = t.getSemantics(_key('guest-pill')).label;
      expect(label, contains('For Ali'));
      expect(label, contains('Who is riding?'));
    });

    testWidgets('a long name is cut with an ellipsis', (t) async {
      GuestRiderDraft.instance.choose(
        'Abcdefghijklmnopqrstuvwxyzabcdefghij Om',
      );
      await pump(t, guest: Future.value(true), width: 320);
      final text = t.widget<Text>(
        find.descendant(of: _key('guest-pill'), matching: find.byType(Text)),
      );
      expect(text.overflow, TextOverflow.ellipsis);
      expect(t.takeException(), isNull);
    });

    testWidgets('sv and fr', (t) async {
      addTearDown(() => L10n.use('en'));
      L10n.use('sv');
      await pump(t, guest: Future.value(true), locale: const Locale('sv'));
      expect(find.text('För mig'), findsOneWidget);
      L10n.use('fr');
      await pump(t, guest: Future.value(true), locale: const Locale('fr'));
      expect(find.text('Pour moi'), findsOneWidget);
    });
  });

  group('R3 Who is riding?', () {
    testWidgets('opens with Me chosen; closed without Done = no change', (
      t,
    ) async {
      await pump(t, guest: Future.value(true));
      await t.tap(_key('guest-pill'));
      await t.pumpAndSettle();
      expect(find.text('Who is riding?'), findsOneWidget);
      expect(_key('guest-who-me'), findsOneWidget);
      expect(_key('guest-who-add'), findsOneWidget);
      // A plain plus, no circle (owner 2027-01-02, 06-vem-aker.png).
      expect(
        find.descendant(
          of: _key('guest-who-add'),
          matching: _key('guest-who-plus'),
        ),
        findsOneWidget,
      );
      expect(find.byType(RiderStickerIcon), findsNothing);
      // Me: Movera's own face, no letter and no circle.
      expect(
        find.descendant(
          of: _key('guest-who-me'),
          matching: _key('guest-who-face'),
        ),
        findsOneWidget,
      );
      expect(_key('guest-who-done'), findsOneWidget);
      expect(
        // ignore: deprecated_member_use
        t.widget<Radio<String?>>(find.byType(Radio<String?>).first).groupValue,
        isNull,
      );
      await t.tapAt(const Offset(195, 100));
      await t.pumpAndSettle();
      expect(find.text('Who is riding?'), findsNothing);
      expect(GuestRiderDraft.instance.name, isNull);
    });

    testWidgets('guest -> Me + Done = no guestName', (t) async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await pump(t, guest: Future.value(true));
      await t.tap(_key('guest-pill'));
      await t.pumpAndSettle();
      expect(find.text('Ali Omar'), findsOneWidget);
      await t.tap(_key('guest-who-me'));
      await t.tap(_key('guest-who-done'));
      await t.pumpAndSettle();
      expect(GuestRiderDraft.instance.name, isNull);
      expect(find.text('For me'), findsOneWidget);
      // Tap again: Ali is still offered for this booking.
      await t.tap(_key('guest-pill'));
      await t.pumpAndSettle();
      await t.tap(_key('guest-who-guest'));
      await t.tap(_key('guest-who-done'));
      await t.pumpAndSettle();
      expect(GuestRiderDraft.instance.name, 'Ali Omar');
    });

    testWidgets('changed choice then closed without Done = no change', (
      t,
    ) async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await pump(t, guest: Future.value(true));
      await t.tap(_key('guest-pill'));
      await t.pumpAndSettle();
      await t.tap(_key('guest-who-me'));
      await t.pump();
      await t.tapAt(const Offset(195, 100));
      await t.pumpAndSettle();
      expect(GuestRiderDraft.instance.name, 'Ali Omar');
    });
  });

  group('R4 Add someone', () {
    Future<void> openAdd(
      WidgetTester t, {
      double width = 390,
      double scale = 1,
    }) async {
      await pump(t, guest: Future.value(true), width: width, scale: scale);
      await t.tap(_key('guest-pill'));
      await t.pumpAndSettle();
      await t.tap(_key('guest-who-add'));
      await t.pumpAndSettle();
    }

    bool addEnabled(WidgetTester t) =>
        t.widget<FilledButton>(_key('guest-add-rider')).onPressed != null;

    testWidgets('Add rider faded until a valid name; then For Ali', (t) async {
      await openAdd(t);
      expect(find.text('Add someone'), findsWidgets);
      expect(find.text('First name'), findsWidgets);
      expect(
        find.text(
          'The driver sees this name. Calls and messages from '
          'the driver still come to you.',
        ),
        findsOneWidget,
      );
      expect(addEnabled(t), isFalse);
      await t.enterText(_key('guest-first'), 'Ali');
      await t.pump();
      expect(addEnabled(t), isTrue);
      await t.enterText(_key('guest-last'), 'Omar');
      await t.pump();
      await t.tap(_key('guest-add-rider'));
      await t.pumpAndSettle();
      expect(GuestRiderDraft.instance.name, 'Ali Omar');
      expect(find.text('For Ali'), findsOneWidget);
      expect(find.text('Add someone'), findsNothing);
    });

    testWidgets('an invalid name: one short line, Add rider off', (t) async {
      await openAdd(t);
      await t.enterText(_key('guest-first'), 'Ali2');
      await t.pump();
      expect(_key('guest-invalid'), findsOneWidget);
      expect(find.text('Letters only, 2 to 40.'), findsOneWidget);
      expect(addEnabled(t), isFalse);
      await t.enterText(_key('guest-first'), 'Ali');
      await t.pump();
      expect(_key('guest-invalid'), findsNothing);
    });

    testWidgets('over 40 in total is invalid', (t) async {
      await openAdd(t);
      await t.enterText(_key('guest-first'), 'Abcdefghijklmnopqrst');
      await t.enterText(_key('guest-last'), 'Abcdefghijklmnopqrstu');
      await t.pump();
      expect(addEnabled(t), isFalse);
    });

    testWidgets('the active field has a black frame', (t) async {
      await openAdd(t);
      await t.tap(_key('guest-first'));
      await t.pump();
      final deco =
          t.widget<TextField>(_key('guest-first')).decoration!.focusedBorder!
              as OutlineInputBorder;
      expect(deco.borderSide.color, RiderLook.ink);
      expect(deco.borderSide.width, 2);
    });

    testWidgets('contacts card fills the name (mocked channel)', (t) async {
      const channel = MethodChannel(ContactNamePicker.channelName);
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(
        channel,
        (c) async => {'displayName': 'Ali Omar'},
      );
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await openAdd(t);
      await t.tap(_key('guest-contacts'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(_key('guest-first')).controller!.text, 'Ali');
      expect(t.widget<TextField>(_key('guest-last')).controller!.text, 'Omar');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('no contacts card off iOS/Android (web/desktop)', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await openAdd(t);
      expect(_key('guest-contacts'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('above the keyboard', (t) async {
      await openAdd(t);
      t.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(_key('guest-add-rider')).dy,
        lessThanOrEqualTo(844 - 300),
      );
    });

    for (final (width, scale) in [(320.0, 1.3), (320.0, 2.0), (390.0, 2.0)]) {
      testWidgets('${width.round()} pt at text $scale: no overflow', (t) async {
        await openAdd(t, width: width, scale: scale);
        expect(t.takeException(), isNull);
        expect(_key('guest-add-rider'), findsOneWidget);
      });
    }
  });
}

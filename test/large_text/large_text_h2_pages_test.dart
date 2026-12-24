import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/destination_search/presentation/address_suggestion_list.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/address_picker_layout.dart';
import 'package:movera_rider/features/home/presentation/widgets/place_type_sheet.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

import '../responsive/responsive_harness.dart';

/// Row L-RIDER-LARGE-TEXT-20 (ledger 999, the rider tapping machine
/// 1176abef): at text 2.0 and larger these rider pages ran over their
/// edges. Each is opened as the machine reached it, on three phones, in
/// English, Swedish and French, at large text: no overflow. The
/// repairs only wrap or scroll; at text 1.0 nothing changes.
/// Text 2.0 on three phones; 3.12 on the 393 phone. Pages whose header
/// cannot fit at 3.12 on a small phone without a new look are left to the
/// owner (report, with a picture).
const _cases = [
  (2.0, Size(320, 568)),
  (2.0, Size(375, 667)),
  (2.0, Size(393, 852)),
  (3.12, Size(393, 852)),
];
const _languages = ['en', 'sv', 'fr'];

typedef _Open = Future<void> Function(WidgetTester tester);

/// One case per page: how to build it and what to tap to reach the state.
final Map<String, (Widget Function(), _Open)> _pages = {
  'Ride history, How it works sheet': (
    () => const RideHistory(),
    (t) async {
      await t.tap(find.byIcon(Icons.info_outline_rounded));
      await _settle(t);
    },
  ),
  'Saved places pop-up': (
    () => const Scaffold(
      body: PlacesPopup(
        places: [
          PopupPlace(
            kind: 'home',
            title: 'Home',
            address: 'Drottninggatan 108',
          ),
          PopupPlace(kind: 'work', title: 'Work', address: 'Kungsgatan 2'),
        ],
        recent: ['Vasagatan 10, 111 20 Stockholm', 'Odenplan, Stockholm'],
      ),
    ),
    _settle,
  ),
  // As Home opens it (home_route_flow.dart, _openAddPlacePicker): in a
  // bottom sheet, every type, French labels being the longest.
  'Add place, What place to save sheet': (
    () => Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => MoveraSheet.show<String>(
              context: context,
              backgroundColor: Colors.transparent,
              builder: (sheet) => PlaceTypeSheet(
                types: const [
                  'gym',
                  'mall',
                  'school',
                  'airport',
                  'family',
                  'restaurant',
                  'other',
                ],
                label: (type) => switch (type) {
                  'gym' => sheet.l10n.placeGym,
                  'mall' => sheet.l10n.placeMall,
                  'school' => sheet.l10n.placeSchool,
                  'airport' => sheet.l10n.placeAirport,
                  'family' => sheet.l10n.placeFamily,
                  'restaurant' => sheet.l10n.placeRestaurant,
                  _ => sheet.l10n.placeOther,
                },
                icon: (_) => Icons.place_outlined,
                onPick: (type) => Navigator.pop(sheet, type),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    (t) async {
      await t.tap(find.text('open'));
      await _settle(t);
    },
  ),
  'Book later, When should we pick you up': (_bookLater, _settle),
  'Book later, Select date sheet': (
    _bookLater,
    (t) async {
      await t.tap(find.text(L10n.current.date).first);
      await _settle(t);
    },
  ),
  // The search screen's plain list, Use current location first (with the
  // address under it), as the destination search shows it.
  'Search, Use current location row': (
    () => Scaffold(
      body: AddressSuggestionList(
        suggester: AddressSuggester(),
        onPick: (_) {},
        style: AddressSuggestionStyle.plain,
        onUseCurrentLocation: () {},
        currentLocationLabel: L10n.current.currentLocation,
        currentLocationDetail: 'Drottninggatan 108, 113 60 Stockholm',
      ),
    ),
    _settle,
  ),
  // Set Home / Work / place address: it opens with the keyboard up (40 %
  // of the phone, about an iPhone keyboard with its word bar).
  'Set address page, keyboard up': (
    () => AddressPickerPage(
      title: L10n.current.setHomeAddress,
      onClose: () {},
      closeTooltip: L10n.current.close,
      children: [
        const TextField(),
        // As home_address_pickers.dart builds it.
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 6; i++)
                  ListTile(title: Text('Drottninggatan 10$i')),
              ],
            ),
          ),
        ),
      ],
    ),
    (t) async {
      final size = t.view.physicalSize / t.view.devicePixelRatio;
      t.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
      addTearDown(t.view.resetViewInsets);
      await _settle(t);
    },
  ),
  'Support, Help': (() => SupportHome(loadRides: () async => [_ride]), _settle),
  'Support, Select an issue': (() => SelectIssue(ride: _ride), _settle),
  'Support, Help articles': (() => const HelpArticles(), _settle),
  'Support, Support cases': (() => const SupportMessages(), _settle),
  'Support message, keyboard up': (
    () => SupportChat(ride: _ride),
    (t) async {
      final size = t.view.physicalSize / t.view.devicePixelRatio;
      t.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
      addTearDown(t.view.resetViewInsets);
      await _settle(t);
    },
  ),
  'Plan your ride': (_planYourRide, _settle),
  'Plan your ride, keyboard up': (_planYourRide, _keyboardUp),
};

Future<void> _keyboardUp(WidgetTester t) async {
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  t.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
  addTearDown(t.view.resetViewInsets);
  await _settle(t);
}

/// As the airport tests build it: pickup known, the destination asked,
/// one stop allowed, Home and Work saved, two recent places.
Widget _planYourRide() => RoutePickerPage(
  pickupAddress: 'Sveavägen 1, 111 57 Stockholm',
  destinationAddress: '',
  stops: const [],
  stopsSupported: true,
  initialField: 'destination',
  capture: EarlyInputCapture(),
  here: const GeoPoint(59.33, 18.06),
  homeAddress: 'Drottninggatan 108, 113 60 Stockholm',
  workAddress: 'Kungsgatan 2, 111 43 Stockholm',
  recent: const ['Vasagatan 10, Stockholm', 'Odenplan, Stockholm'],
  airports: AirportRepository(get: (_) async => {'items': []}),
  onPickOnMap: ({required pickup, required address}) async => null,
  onFinish: (_) async => null,
);

final _ride = SupportRide(
  id: 'rsv_l10n',
  title: 'Arlanda Express',
  when: DateTime(2026, 10, 3, 14, 5),
  price: 522,
  image: 'missing.png',
);

Widget _bookLater() => ScheduleDateTimeSelector(
  body: const SizedBox.shrink(),
  now: () => DateTime(2026, 12, 24, 10),
  onConfirm: () {},
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => L10n.use('en'));

  for (final page in _pages.entries) {
    for (final language in _languages) {
      for (final (text, phone) in _cases) {
        {
          final label =
              '${page.key}, $language, text $text, '
              '${phone.width.toInt()}x${phone.height.toInt()}';
          testWidgets('$label: nothing runs over its edge', (t) async {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            L10n.use(language);
            final errors = await collectFlutterErrors(() async {
              await pumpMoveraScreen(
                t,
                page.value.$1(),
                viewport: phone,
                textScale: text,
                locale: Locale(language),
              );
              await _settle(t);
              await page.value.$2(t);
            });
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 2));
            debugDefaultTargetPlatformOverride = null;
            expect(errors, isEmpty, reason: '$label:\n${errors.join('\n')}');
          });
        }
      }
    }
  }
}

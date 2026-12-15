import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/auth/presentation/rider_name.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card_page.dart';
import 'package:movera_rider/features/ride_complete/presentation/give_review.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';

// Owner 2026-12-04 (Fable E): with the done key on every field, each
// field's submit is unchanged: a focus chain moves on without the keyboard
// closing in between, the last field saves once, a message field closes
// the keyboard without a line break.
class _Transport implements TripMessagesTransport {
  final sent = <String>[];
  @override
  Future<ChatMessage> send(
    String tripId,
    String text, {
    required String idempotencyKey,
  }) async {
    sent.add(text);
    return ChatMessage(text: text, sender: ChatMessageSender.rider);
  }

  @override
  Future<List<ChatMessage>> list(String tripId) async => const [];
}

class _Geocoder extends AppGeocoding {
  final searches = <String>[];
  @override
  Future<PlaceResult?> geocodeAddress(String address) async {
    searches.add(address);
    return null;
  }

  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

int _hides(WidgetTester tester) =>
    tester.testTextInput.log.where((c) => c.method == 'TextInput.hide').length;

FocusNode _focusOf(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    .focusNode;

Future<void> _done(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('name: done on first name moves to last name, keyboard stays', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(home: RiderNameScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final fields = find.byType(TextField);
    await tester.showKeyboard(fields.at(0));
    await tester.enterText(fields.at(0), 'Anna');
    tester.testTextInput.log.clear();
    await _done(tester);
    expect(_focusOf(tester, fields.at(1)).hasFocus, isTrue);
    expect(_hides(tester), 0);
  });

  testWidgets('add card: number -> expiry -> CVC -> holder, keyboard stays, '
      'saves once on the last', (tester) async {
    phone(tester);
    final cards = SavedCardsController(store: MemorySavedCardsStore());
    await tester.pumpWidget(
      MaterialApp(
        home: AddCardPage(cards: cards, now: DateTime(2026, 10, 13)),
      ),
    );
    await tester.pumpAndSettle();
    const order = [
      ('add-card-number', '4242424242424242'),
      ('add-card-expiry', '0828'),
      ('add-card-cvc', '123'),
      ('add-card-holder', 'Anna Berg'),
    ];
    for (final (key, text) in order) {
      await tester.enterText(find.byKey(ValueKey(key)), text);
    }
    await tester.pump();
    await tester.showKeyboard(find.byKey(const ValueKey('add-card-number')));
    tester.testTextInput.log.clear();
    for (var i = 0; i < order.length - 1; i++) {
      await _done(tester);
      expect(
        _focusOf(tester, find.byKey(ValueKey(order[i + 1].$1))).hasFocus,
        isTrue,
        reason: 'done on ${order[i].$1}',
      );
    }
    expect(_hides(tester), 0);
    await _done(tester);
    await tester.pumpAndSettle();
    expect(cards.list(), hasLength(1));
  });

  testWidgets('review comment: done closes the keyboard, no line break', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: RideCompletedGiveReview()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rating-star-4')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('rating-comment'));
    await tester.enterText(field, 'Fin resa');
    await _done(tester);
    expect(_focusOf(tester, field).hasFocus, isFalse);
    expect(tester.widget<TextField>(field).controller!.text, 'Fin resa');
  });

  testWidgets('support message: done sends it once and adds no line break', (
    tester,
  ) async {
    phone(tester);
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SupportChat(
          contact: const SupportContact(email: ''),
          sendHelp: ({required text}) async => sent.add(text),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('support-message-field'));
    await tester.enterText(field, 'Hjälp mig');
    await _done(tester);
    await tester.pumpAndSettle();
    expect(sent, ['Hjälp mig']);
    expect(sent.single.contains('\n'), isFalse);
  });

  testWidgets('schedule ride: done on pickup moves to drop-off, keyboard '
      'stays', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => const MaterialApp(home: ScheduleRide()),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsAtLeastNWidgets(2));
    await tester.showKeyboard(fields.at(0));
    await tester.enterText(fields.at(0), 'Sveavägen 1');
    tester.testTextInput.log.clear();
    await _done(tester);
    expect(_focusOf(tester, fields.at(1)).hasFocus, isTrue);
    expect(_hides(tester), 0);
  });

  testWidgets('route picker: done chooses the first row', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Object? finished;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: RoutePickerPage(
            pickupAddress: 'Floravägen, Södertälje',
            destinationAddress: '',
            stops: const [],
            stopsSupported: true,
            initialField: 'destination',
            capture: EarlyInputCapture(),
            here: const GeoPoint(59.19, 17.62),
            homeAddress: null,
            workAddress: null,
            recent: const ['Stockholm Arlanda Airport, 190 45 Stockholm'],
            // Not an airport test: no airport list (the app's own would call
            // the real server from the test).
            airports: AirportRepository(get: (_) async => {'items': []}),
            onPickOnMap: ({required pickup, required address}) async => null,
            onFinish: (selection) async {
              finished = selection;
              return null;
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final field = find.byKey(const ValueKey('route-picker-field-destination'));
    await tester.enterText(field, 'Arlanda');
    await tester.pump(const Duration(milliseconds: 500));
    await _done(tester);
    await tester.pump(const Duration(seconds: 1));
    final text = tester.widget<TextField>(field).controller!.text;
    // ignore: avoid_print
    print('route picker after done: "$text", finished: $finished');
    expect(finished, isNotNull);
    expect(text, contains('Arlanda Airport'));
  });

  testWidgets('chat: done with text sends once, empty sends nothing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transport = _Transport();
    final chat = MessagesController(transport: transport, rideId: 'trp_k1');
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Chat(rideId: 'trp_k1', controller: chat),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final field = find.descendant(
      of: find.byKey(const ValueKey('chat-field')),
      matching: find.byType(TextFormField),
    );
    await tester.showKeyboard(field);
    await tester.enterText(field, '');
    await _done(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(transport.sent, isEmpty);
    await tester.showKeyboard(field);
    await tester.enterText(field, 'Jag kommer');
    await _done(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(transport.sent, ['Jag kommer']);
  });

  testWidgets('confirm pickup spot: done runs the address lookup once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final geocoder = _Geocoder();
    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmPickupSpot(
          initialPosition: const LatLng(59.19, 17.62),
          initialAddress: 'Klockarvägen 1',
          geocoding: geocoder,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Storgatan 1');
    await _done(tester);
    await tester.pumpAndSettle();
    expect(geocoder.searches, hasLength(1));
  });
}

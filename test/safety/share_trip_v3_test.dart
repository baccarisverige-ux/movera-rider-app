// Share trip v3 (contract v0.18.185 contract.json#shareTripV3; owner
// 2026-11-29 "Yes, build v3", Rules plan/screens-2026-11-29/share-trip/
// new-mockup-v3): the Share sheet ticks saved contacts, adds a number
// (saved to the emergency contacts), sends with WhatsApp (wa.me) or SMS one
// contact after another; "Dela med…" is not shown. Also the Dela resestatus
// switches fix (Rider.safety.tripShare / tripShareAuto) and the Trip share
// page's row ripple. `SHARE_OUT=dir` also writes the sv screenshots
// (393x852 at 2x, Poppins).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/application/share_trip_actions.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final String _out = Platform.environment['SHARE_OUT'] ?? '';
const _pop =
    '/tmp/claude-0/-home-user-Rules/d060db8a-999b-50ab-b1f5-d1356b0c784a/scratchpad/poppins';
const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _url = 'https://share.example.test/s/AbCdEfGhIjKlMnOpQrStUv';

Future<void> _fonts() async {
  if (_out.isEmpty) return;
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    roboto.addFont(bytes('$_pop/Poppins-$w.ttf'));
  }
  await roboto.load();
  for (final (family, w) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_400', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
    ('Poppins', 'Regular'),
  ]) {
    await (FontLoader(family)..addFont(bytes('$_pop/Poppins-$w.ttf'))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$flutterRoot/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

final _key = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_out.isEmpty) return;
  final render =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// movera-server: the rider profile (safety), the emergency contacts and
/// the trip's share link.
class _Server {
  bool pinAlways = false;
  bool tripShare = false;
  bool tripShareAuto = false;
  int version = 7;
  final patches = <Map<String, dynamic>>[];
  final puts = <List<dynamic>>[];
  Map<String, dynamic> contacts = {'items': <Object>[], 'updatedAt': null};

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Map<String, dynamic> get _safety => {
    'pinAlways': pinAlways,
    'tripShare': tripShare,
    'tripShareAuto': tripShareAuto,
  };

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/api/v1/rider/profile') {
      if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        patches.add(body);
        final safety = body['safety'] as Map<String, dynamic>;
        if (body['expectedVersion'] != version || safety.isEmpty) {
          return _json(409, {'code': 'version_mismatch', 'message': 'x'});
        }
        pinAlways = safety['pinAlways'] as bool? ?? pinAlways;
        tripShare = safety['tripShare'] as bool? ?? tripShare;
        tripShareAuto = safety['tripShareAuto'] as bool? ?? tripShareAuto;
        version++;
      }
      return _json(200, {
        'riderId': 'rdr_1',
        'firstName': 'Anna',
        'status': 'active',
        'version': version,
        'outstanding': null,
        'safety': _safety,
      });
    }
    if (path == '/api/v1/rider/emergency-contacts') {
      if (request.method == 'PUT') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        puts.add(body['items'] as List<dynamic>);
        contacts = {...body, 'updatedAt': '2026-11-29T08:00:00Z'};
      }
      return _json(200, contacts);
    }
    if (path == '/api/v1/rider/trips/t1/share') {
      if (request.method == 'POST') {
        return _json(201, {
          'shareId': 'sh_1',
          'tripId': 't1',
          'url': _url,
          'createdAt': '2026-11-29T08:00:00Z',
          'expiresAt': '2099-01-01T00:00:00Z',
          'endsAtDropoff': true,
        });
      }
      return _json(200, {'items': <Object>[]});
    }
    return _json(404, {'code': 'not_found', 'message': 'no'});
  }
}

Map<String, Object> _c(String name, String n, {bool share = false}) => {
  'name': name,
  'phone': '+4670000000$n',
  'shareTrips': share,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  late _Server server;
  late List<Uri> opened;

  SafetyController live() => SafetyController(
    session: SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
      api: ApiClient(client: MockClient(server.handle), env: _staging),
    ),
    emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SafetyStore.resetShared();
    SafetyController.resetShared();
    ServerFeatures.clear();
    ServerFeatures.apply({'shareTrip': true});
    server = _Server();
    opened = [];
    ShareTripActions.launcher = (uri) async {
      opened.add(uri);
      return true;
    };
    ShareTripActions.appLauncher = (uri) async {
      opened.add(uri);
      return true;
    };
    ShareTripActions.sharer = (_) async {};
  });
  tearDown(() {
    ShareTripActions.reset();
    ServerFeatures.clear();
    SafetyController.sharedForTest = null;
  });

  void three({Set<String> shared = const {}}) {
    server.contacts = {
      'items': [
        _c('Anna Exempel', '1', share: shared.contains('Anna')),
        _c('Erik Test', '2', share: shared.contains('Erik')),
        _c('Sara Prov', '3', share: shared.contains('Sara')),
      ],
      'updatedAt': '2026-11-29T07:00:00Z',
    };
  }

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget app(Widget home) {
    L10n.use('sv');
    addTearDown(() => L10n.use('en'));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('sv'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The whole navigator: the sheet and the popup are routes above home.
      builder: (_, child) => RepaintBoundary(key: _key, child: child),
      home: home,
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
  }

  /// The live trip screen behind (grey) with the Share sheet opened on it.
  Future<void> openSheet(WidgetTester tester, SafetyController ctl) async {
    await phone(tester);
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: const Color(0xFF9B9B9B),
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () =>
                    showShareTripSheet(context, rideId: 't1', controller: ctl),
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  final whatsApp = find.byKey(const ValueKey('share-trip-whatsapp'));
  final smsButton = find.byKey(const ValueKey('share-trip-sms'));

  group('the Share sheet (v3)', () {
    testWidgets('1-2: rows are tick box + name + number; ticking two shows '
        '"Dela via WhatsApp (2)" and "Skicka SMS (2)"; no "Dela med…"', (
      tester,
    ) async {
      three();
      final ctl = live();
      await tester.runAsync(ctl.load);
      await openSheet(tester, ctl);
      expect(find.text('Dela resan'), findsOneWidget);
      expect(
        find.textContaining('De ser bilen, registreringsnumret'),
        findsOneWidget,
      );
      expect(
        find.text('Länken slutar fungera vid avlämningen.'),
        findsOneWidget,
      );
      expect(find.text('Anna Exempel'), findsOneWidget);
      expect(find.text('+46 70 000 00 01'), findsOneWidget);
      expect(find.text('Lägg till nummer'), findsOneWidget);
      expect(find.text('Dela via WhatsApp'), findsOneWidget);
      expect(find.text('Skicka SMS'), findsOneWidget);
      expect(find.text('Dela med…'), findsNothing, reason: 'hidden, kept');
      expect(find.byKey(const ValueKey('share-trip-with')), findsNothing);
      expect(tester.widget<FilledButton>(whatsApp).onPressed, isNull);
      await _shot(tester, 'rider-sv-1-none-ticked');

      await tap(tester, find.byKey(const ValueKey('share-trip-row-0')));
      await tap(tester, find.byKey(const ValueKey('share-trip-row-1')));
      expect(find.text('Dela via WhatsApp (2)'), findsOneWidget);
      expect(find.text('Skicka SMS (2)'), findsOneWidget);
      await _shot(tester, 'rider-sv-2-two-ticked');
    });

    testWidgets('4: WhatsApp opens wa.me with the live link for one contact '
        'at a time; back in the app the progress state shows', (tester) async {
      three(shared: {'Anna', 'Erik'});
      final ctl = live();
      await tester.runAsync(ctl.load);
      await openSheet(tester, ctl);
      expect(find.text('Dela via WhatsApp (2)'), findsOneWidget);
      await tap(tester, whatsApp);
      expect(opened, hasLength(1));
      expect(opened.single.host, 'wa.me');
      expect(opened.single.path, '/46700000001');
      expect(
        opened.single.queryParameters['text'],
        'Följ min Movera-resa live: $_url',
      );
      expect(
        find.text('Skickat till Anna Exempel. Nästa: Erik Test (1 av 2)'),
        findsOneWidget,
      );
      expect(find.text('Fortsätt till Erik Test'), findsOneWidget);
      expect(find.byKey(const ValueKey('share-trip-sent-0')), findsOneWidget);
      expect(find.text('Skickat'), findsOneWidget);
      expect(find.text('Nästa'), findsOneWidget);
      expect(find.text('Avbryt'), findsOneWidget);
      await _shot(tester, 'rider-sv-4-progress-anna-sent-next-erik');

      await tap(tester, whatsApp);
      expect(opened, hasLength(2));
      expect(opened.last.path, '/46700000002');
      expect(find.text('Skickat till alla (2).'), findsOneWidget);
      expect(find.text('Dela via WhatsApp (2)'), findsOneWidget);
    });

    testWidgets('SMS sends with the existing SMS send, one after another; '
        'Avbryt stops the round', (tester) async {
      three(shared: {'Anna', 'Erik', 'Sara'});
      final ctl = live();
      await tester.runAsync(ctl.load);
      await openSheet(tester, ctl);
      await tap(tester, smsButton);
      expect(opened.single.scheme, 'sms');
      expect(opened.single.path, '+46700000001');
      expect(find.text('Fortsätt till Erik Test'), findsOneWidget);
      await tap(tester, whatsApp);
      expect(opened.last.toString(), startsWith('sms:+46700000002?body='));
      await tap(tester, find.byKey(const ValueKey('share-trip-cancel')));
      expect(opened, hasLength(2));
      expect(find.text('Skicka SMS (3)'), findsOneWidget);
    });

    testWidgets('3: "+ Lägg till nummer" saves to the emergency contacts '
        '(shareTrips true) and the new row is ticked', (tester) async {
      three(shared: {'Anna', 'Erik'});
      final ctl = live();
      await tester.runAsync(ctl.load);
      await openSheet(tester, ctl);
      await tap(tester, find.byKey(const ValueKey('share-trip-add')));
      expect(find.text('Namn'), findsOneWidget);
      expect(find.text('Valfritt'), findsOneWidget);
      expect(find.text('Telefonnummer'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('share-trip-add-phone')),
        '+46 70 000 00 0',
      );
      await settle(tester);
      await _shot(tester, 'rider-sv-3-add-number-popup');
      await tester.enterText(
        find.byKey(const ValueKey('share-trip-add-phone')),
        '+46 70 000 00 04',
      );
      await tester.enterText(
        find.byKey(const ValueKey('share-trip-add-name')),
        'Mia Prov',
      );
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('share-trip-add-save')));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await settle(tester);
      expect(find.byKey(const ValueKey('share-trip-add-dialog')), findsNothing);
      final saved = server.puts.last.last as Map<String, dynamic>;
      expect(saved, {
        'name': 'Mia Prov',
        'phone': '+46700000004',
        'relation': 'Other',
        'shareTrips': true,
      });
      expect(find.text('Mia Prov'), findsOneWidget);
      expect(find.text('Dela via WhatsApp (3)'), findsOneWidget);
      expect(ctl.contacts.map((c) => c.name), contains('Mia Prov'));
    });

    testWidgets('no saved number: the popup opens first; a name left empty '
        'saves the number as the name', (tester) async {
      final ctl = live();
      await tester.runAsync(ctl.load);
      await openSheet(tester, ctl);
      expect(find.byKey(const ValueKey('share-trip-add-dialog')), findsOne);
      await tester.enterText(
        find.byKey(const ValueKey('share-trip-add-phone')),
        '070 000 00 01',
      );
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('share-trip-add-save')));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await settle(tester);
      expect(server.puts.last.single, {
        'name': '070 000 00 01',
        'phone': '+46700000001',
        'relation': 'Other',
        'shareTrips': true,
      });
      expect(find.text('Dela via WhatsApp (1)'), findsOneWidget);
    });

    testWidgets('"Dela varje resa automatiskt" on: the sheet opens by itself '
        'with the trip-share contacts ticked', (tester) async {
      three(shared: {'Anna', 'Sara'});
      server
        ..tripShare = true
        ..tripShareAuto = true;
      final ctl = live();
      await tester.runAsync(ctl.load);
      SafetyController.sharedForTest = ctl;
      await phone(tester);
      late BuildContext context;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      var opens = 0;
      await tester.runAsync(
        () => ctl.autoShareRide(
          't1',
          openSheet: () async {
            opens++;
            showShareTripSheet(context, rideId: 't1', controller: ctl);
          },
        ),
      );
      await settle(tester);
      expect(opens, 1);
      expect(find.text('Dela via WhatsApp (2)'), findsOneWidget);
    });
  });

  test('every new text is the contract\'s (shareTripV3.texts, sv/fr/en)', () {
    final contract =
        jsonDecode(File('contracts/contract.json').readAsStringSync())
            as Map<String, dynamic>;
    final texts =
        (contract['shareTripV3'] as Map<String, dynamic>)['texts']
            as Map<String, dynamic>;
    for (final lang in ['sv', 'fr', 'en']) {
      final arb =
          jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync())
              as Map<String, dynamic>;
      final mine = texts[lang] as Map<String, dynamic>;
      expect(mine, hasLength(13), reason: lang);
      for (final entry in mine.entries) {
        expect(arb[entry.key], entry.value, reason: '$lang ${entry.key}');
      }
    }
  });
}

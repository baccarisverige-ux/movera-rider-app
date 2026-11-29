// Dela resestatus fix + Trip share ripple, Share trip v3 (contract v0.18.185 contract.json#shareTripV3; owner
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
import 'package:movera_rider/features/safety/domain/safety_preferences.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';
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
      home: RepaintBoundary(key: _key, child: home),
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  group('Dela resestatus (Rider.safety.tripShare / tripShareAuto)', () {
    testWidgets('the switches stay on: PATCH /rider/profile safety, and a '
        'fresh start reads them back from the server', (tester) async {
      await phone(tester);
      three(shared: {'Anna', 'Erik'});
      final ctl = live();
      await tester.runAsync(ctl.load);
      // No ignore of Flutter's "ink splashes may be invisible" check: the
      // rows must have their own Material (the missing ripple fix).
      await tester.pumpWidget(app(TripSharePage(controller: ctl)));
      await settle(tester);
      final switches = find.byType(Switch);
      expect(tester.widget<Switch>(switches.at(0)).value, isFalse);
      await tap(tester, switches.at(0));
      expect(server.patches.last, {
        'expectedVersion': 7,
        'safety': {'tripShare': true, 'tripShareAuto': false},
      });
      expect(tester.widget<Switch>(switches.at(0)).value, isTrue);
      await tap(tester, switches.at(1));
      expect(server.patches.last['safety'], {
        'tripShare': true,
        'tripShareAuto': true,
      });
      expect(tester.widget<Switch>(switches.at(1)).value, isTrue);
      expect(ctl.error, isNull);
      await _shot(tester, 'rider-sv-5-dela-resestatus-switches-on');

      final again = live();
      await tester.runAsync(again.load);
      expect(again.preferences.tripShareEnabled, isTrue);
      expect(again.preferences.tripShareMode, TripShareMode.auto);
      expect(again.shareStatusLabel(), 'Varje resa');
    });

    testWidgets('a Trip share row has its own Material: the tap ripple shows '
        '(no "ink splashes may be invisible")', (tester) async {
      await phone(tester);
      three(shared: {'Anna'});
      server.tripShare = true;
      final ctl = live();
      await tester.runAsync(ctl.load);
      await tester.pumpWidget(app(TripSharePage(controller: ctl)));
      await settle(tester);
      final tile = find.widgetWithText(CheckboxListTile, 'Erik Test');
      final material = find.ancestor(of: tile, matching: find.byType(Material));
      final card = find.byKey(const ValueKey('trip-share-contacts-card'));
      expect(card, findsOneWidget);
      expect(tester.widget(card), isA<Material>());
      expect(
        find.descendant(of: card, matching: tile),
        findsOneWidget,
        reason: 'the nearest Material of the row is the card',
      );
      expect(material, findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('the contacts carry "Share trips" on the server', () {
    test('PUT sends shareTrips; GET reads it back', () async {
      three(shared: {'Erik'});
      final ctl = live();
      await ctl.load();
      expect(ctl.contacts.map((c) => '${c.name}:${c.shareTrips}').toList(), [
        'Anna Exempel:false',
        'Erik Test:true',
        'Sara Prov:false',
      ]);
      await ctl.addContact(name: 'Ny', phone: '0700000004', shareTrips: true);
      final last = server.puts.last.last as Map<String, dynamic>;
      expect(last['shareTrips'], isTrue);
      expect(last['phone'], '+46700000004');
    });
  });
}

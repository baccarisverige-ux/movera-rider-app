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
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/pin_verification_page.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract v0.18.175 (contract.json#pinPerZone; owner 2026-11-28 "the rider
/// can turn on PIN on all my rides", "the Safety PIN row always shows",
/// texts OK; Rules plan/PLAN-0.18.175-pin-per-zone.md A4): on movera-server
/// Safety > PIN has the rider's own switch, bound to Rider.safety.pinAlways
/// (GET / PATCH /rider/profile), the area note when features.pin is on, and
/// the row always shows. `PIN_OUT=dir` also writes the sv screenshots.
final String _out = Platform.environment['PIN_OUT'] ?? '';
const _pop =
    '/tmp/claude-0/-home-user-Rules/d060db8a-999b-50ab-b1f5-d1356b0c784a/scratchpad/poppins';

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

/// movera-server: the rider profile with safety.pinAlways and a version.
class _Server {
  bool pinAlways = false;
  int version = 4;
  bool failPatch = false;
  bool conflictOnce = false;
  final patches = <Map<String, dynamic>>[];

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/api/v1/rider/profile') {
      if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        patches.add(body);
        if (failPatch) return _json(500, {'code': 'internal', 'message': 'x'});
        if (conflictOnce) {
          conflictOnce = false;
          version++;
          return _json(409, {
            'code': 'version_mismatch',
            'message': 'Changed.',
          });
        }
        if (body['expectedVersion'] != version) {
          return _json(409, {
            'code': 'version_mismatch',
            'message': 'Changed.',
          });
        }
        pinAlways = (body['safety'] as Map)['pinAlways'] == true;
        version++;
      }
      return _json(200, {
        'riderId': 'rdr_1',
        'firstName': 'Anna',
        'status': 'active',
        'version': version,
        'outstanding': null,
        'safety': {'pinAlways': pinAlways},
      });
    }
    return _json(200, {'items': <Object>[], 'updatedAt': null});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });
  late _Server server;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SafetyStore.resetShared();
    SafetyRepository.resetShared();
    SafetyController.resetShared();
    ServerFeatures.clear();
    server = _Server();
  });
  tearDown(ServerFeatures.clear);

  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );

  SafetyController live() => SafetyController(
    session: SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
      api: ApiClient(client: MockClient(server.handle), env: staging),
    ),
  );

  Widget app(Widget home, {String locale = 'en'}) {
    L10n.use(locale);
    addTearDown(() => L10n.use('en'));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: RepaintBoundary(key: _key, child: home),
    );
  }

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  final toggle = find.byKey(const ValueKey('pin-always-switch'));
  final areaNote = find.byKey(const ValueKey('pin-area-always'));

  testWidgets('the Safety > PIN row always shows on live, also with the '
      'area PIN off; Off until the rider turns it on', (tester) async {
    ServerFeatures.apply({'pin': false});
    final ctl = live();
    await ctl.load();
    await tester.pumpWidget(app(SafetyHub(controller: ctl)));
    await tester.pumpAndSettle();
    expect(find.text('PIN verification'), findsOneWidget);
    expect(ctl.pinStatusLabel(), 'Off');
    server.pinAlways = true;
    await ctl.refreshPinAlways();
    expect(ctl.pinStatusLabel(), 'On');
  });

  testWidgets('the switch reads the profile and turns the PIN on with '
      'PATCH /rider/profile { expectedVersion, safety: { pinAlways } }', (
    tester,
  ) async {
    await phone(tester);
    final ctl = live();
    await ctl.load();
    await tester.pumpWidget(
      app(PinVerificationPage(controller: ctl), locale: 'sv'),
    );
    await tester.pumpAndSettle();
    expect(toggle, findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.text('PIN på alla mina resor'), findsOneWidget);
    expect(
      find.text(
        'Föraren måste skriva in din kod innan resan startar. Visa koden för '
        'föraren i bilen.',
      ),
      findsOneWidget,
    );
    expect(areaNote, findsNothing, reason: 'the area does not ask');
    await _shot(tester, 'rider-sv-1-safety-pin-switch-off');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(server.patches.last, {
      'expectedVersion': 4,
      'safety': {'pinAlways': true},
    });
    expect(server.pinAlways, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(ctl.pinStatusLabel(), 'På');
    await _shot(tester, 'rider-sv-2-safety-pin-switch-on');
  });

  testWidgets('the area note shows when the zone asks for a PIN '
      '(features.pin)', (tester) async {
    await phone(tester);
    ServerFeatures.apply({'pin': true});
    final ctl = live();
    await ctl.load();
    await tester.pumpWidget(
      app(PinVerificationPage(controller: ctl), locale: 'sv'),
    );
    await tester.pumpAndSettle();
    expect(areaNote, findsOneWidget);
    expect(find.text('Det här området kräver alltid en PIN.'), findsOneWidget);
    expect(ctl.pinStatusLabel(), 'På');
    await _shot(tester, 'rider-sv-3-safety-pin-area-note');
  });

  testWidgets('a 409 version_mismatch reads the version again and sends once '
      'more', (tester) async {
    final ctl = live();
    await ctl.load();
    server.conflictOnce = true;
    await ctl.setPinAlways(true);
    expect(server.patches, hasLength(2));
    expect(server.pinAlways, isTrue);
    expect(ctl.pinAlways, isTrue);
    expect(ctl.error, isNull);
  });

  testWidgets('a failed save keeps Off and says so', (tester) async {
    final ctl = live();
    await ctl.load();
    server.failPatch = true;
    await ctl.setPinAlways(true);
    expect(ctl.pinAlways, isFalse);
    expect(ctl.error, isNotNull);
  });

  test('the words in sv / fr / en (owner OK 2026-11-28, plan A7)', () {
    final sv = lookupAppLocalizations(const Locale('sv'));
    final fr = lookupAppLocalizations(const Locale('fr'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(sv.pinAlwaysTitle, 'PIN på alla mina resor');
    expect(fr.pinAlwaysTitle, 'PIN sur tous mes trajets');
    expect(en.pinAlwaysTitle, 'PIN on all my rides');
    expect(sv.pinAreaAlways, 'Det här området kräver alltid en PIN.');
    expect(fr.pinAreaAlways, 'Cette zone demande toujours un PIN.');
    expect(en.pinAreaAlways, 'This area always asks for a PIN.');
    expect(fr.pinAlwaysHelp, startsWith('Le chauffeur doit saisir votre code'));
  });
}

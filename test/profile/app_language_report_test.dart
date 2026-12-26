import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/seed_rider_config_repository.dart';
import 'package:movera_rider/core/observability/observability.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.staging.movera.test',
);

/// The rider's server. [app] is `Rider.appLanguage`; [old]: a server that
/// does not know the field (no key in its answers, 400 on the small body).
class _Server {
  _Server({this.app, this.old = false});

  String? app;
  String? account = 'sv';
  bool old;

  /// The profile cannot be read (a start without network).
  bool profileDown = false;
  int version = 3;

  /// The status of the next reports; 200 when null.
  int? refuse;
  Object? lose;

  /// The Idempotency-Key of every report.
  final keys = <String?>[];

  /// Holds the answer of a report until completed.
  Completer<void>? gate;

  /// Every call in order: `GET /profile`, `report fr`, `save`, ...
  final calls = <String>[];
  final reportBodies = <Map<String, dynamic>>[];
  final saveBodies = <Map<String, dynamic>>[];

  Iterable<String> get reports => calls.where((c) => c.startsWith('report'));

  Map<String, dynamic> get rider => {
    'riderId': 'rdr_1',
    'firstName': 'Sara',
    'status': 'active',
    'version': version,
    'language': account,
    if (!old) 'appLanguage': app,
    'consents': {'rideUpdates': true},
  };

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(int status, String reason) => _json({
    'error': {'code': 'x', 'message': 'm', 'reason': reason},
  }, status);

  Future<http.Response> answer(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1/rider', '');
    if (path == '/profile' && request.method == 'GET') {
      calls.add('GET /profile');
      if (profileDown) return _error(503, 'unavailable');
      return _json(rider);
    }
    if (path == '/profile' && request.method == 'PATCH') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body.containsKey('expectedVersion')) {
        calls.add('save');
        saveBodies.add(body);
        // The contract: a save that CHANGES the language and names no
        // appLanguage comes from an older app and empties the report.
        final language = body['language'] as String? ?? account;
        if (body.containsKey('appLanguage')) {
          app = body['appLanguage'] as String?;
        } else if (language != account) {
          app = null;
        }
        account = language;
        version++;
        return _json(rider);
      }
      calls.add('report ${body['appLanguage']}');
      reportBodies.add(body);
      keys.add(request.headers['Idempotency-Key']);
      final wait = gate;
      if (wait != null) await wait.future;
      final lost = lose;
      if (lost != null) throw lost;
      if (old) return _error(400, 'invalid_body');
      final status = refuse;
      if (status != null) return _error(status, 'refused');
      app = body['appLanguage'] as String?;
      return _json(rider);
    }
    if (path == '/cards/setup-intent') {
      calls.add('card text');
      return _json({
        'setupIntentId': 'seti_1',
        'clientSecret': 'seti_1_secret_x',
        'consentText': 'text in $app',
      });
    }
    if (path == '/wallet-agreement') {
      calls.add('wallet text');
      return _json({'version': 1, 'text': 'text in $app', 'accepted': false});
    }
    return _json({});
  }
}

/// The app as it is composed for a real server, with [server] behind it.
AppScope _app(_Server server) => http.runWithClient(
  () => AppScope.composeForEnvironment(_env),
  () => MockClient(server.answer),
);

Future<void> _start(AppScope app) async {
  // The order of the real start: the profile first, then the language.
  await app.profile.hydrateLocalThenServer();
  await app.language.load(config: SeedRiderConfigRepository());
  await _settle();
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'movera_access_token': 'a',
      'movera_refresh_token': 'r',
    });
    binding.platformDispatcher.localeTestValue = const Locale('fr');
    RiderModeration.current.value = RiderModeration.none;
  });
  tearDown(() {
    Observability.reset();
    binding.platformDispatcher.clearLocaleTestValue();
    RiderModeration.current.value = RiderModeration.none;
    L10n.use('en');
  });

  test('at start the language the app shows is sent once, alone', () async {
    final server = _Server();
    final app = _app(server);
    await _start(app);
    expect(L10n.code, 'fr');
    expect(server.reportBodies, [
      {'appLanguage': 'fr'},
    ]);
    // The account's own language is not touched by it.
    expect(server.account, 'sv');
    expect(server.calls, isNot(contains('save')));
    expect(server.keys.single, isNotEmpty);
  });

  test('nothing is sent when the server has it already', () async {
    final server = _Server(app: 'fr');
    final app = _app(server);
    await _start(app);
    expect(server.calls, contains('GET /profile'));
    expect(server.reports, isEmpty);
  });

  test('nothing is ever sent to an older server', () async {
    final server = _Server(old: true);
    final app = _app(server);
    await _start(app);
    await app.language.choose('en');
    await _settle();
    expect(server.calls, contains('GET /profile'));
    expect(server.reports, isEmpty);
  });

  test('after sign-in the language that is shown in the end is sent, '
      'once', () async {
    // No choice on this phone: the account's Swedish wins at sign-in.
    final server = _Server();
    final app = _app(server);
    await app.language.load(config: SeedRiderConfigRepository());
    expect(app.language.code, 'fr');
    await app.profile.hydrateWithLanguage(app.language);
    await _settle();
    expect(L10n.code, 'sv');
    expect(server.reports, ['report sv']);
  });

  test('every change is sent, and the last one stands', () async {
    final server = _Server(app: 'fr');
    final app = _app(server);
    await _start(app);
    await app.language.choose('en');
    await _settle();
    expect(server.reports, ['report en']);
    // Two changes while one is on its way: the server ends with the last.
    server.gate = Completer<void>();
    await app.language.choose('sv');
    await _settle();
    await app.language.choose('fr');
    await app.language.choose('en');
    server.gate!.complete();
    server.gate = null;
    await _settle();
    expect(server.app, 'en');
    expect(L10n.code, 'en');
  });

  test('a start without the profile: the first save that can read it '
      'names the language', () async {
    final server = _Server()..profileDown = true;
    final app = _app(server);
    await _start(app);
    expect(server.reports, isEmpty);
    server.profileDown = false;
    await app.profile.update(app.profile.profile.copyWith(promotions: true));
    await _settle();
    expect(server.app, 'fr');
    expect(server.reports.length + server.saveBodies.length, 1);
  });

  test('signed out: nothing is sent', () async {
    final server = _Server(app: 'fr');
    final app = _app(server);
    await _start(app);
    app.profile.clearLocal();
    await app.language.choose('en');
    await _settle();
    expect(server.reports, isEmpty);
  });

  for (final (name, fail) in <(String, void Function(_Server))>[
    ('a 403', (s) => s.refuse = 403),
    ('a 500', (s) => s.refuse = 500),
    ('no network', (s) => s.lose = http.ClientException('lost')),
  ]) {
    test('$name is silent and is tried again at the next change', () async {
      final server = _Server();
      fail(server);
      final app = _app(server);
      await _start(app);
      expect(server.reports, ['report fr'], reason: 'tried once, no loop');
      expect(RiderModeration.current.value, RiderModeration.none);
      server
        ..refuse = null
        ..lose = null;
      await app.language.choose('en');
      await _settle();
      expect(server.app, 'en');
    });
  }

  group('a save of the profile names the language the app shows', () {
    test('a pick in Account: both in one body, and the server keeps '
        'it', () async {
      final server = _Server(app: 'fr');
      final app = _app(server);
      await _start(app);
      // As pickAppLanguage does it.
      await app.language.choose('en');
      await app.profile.update(app.profile.profile.copyWith(language: 'en'));
      await _settle();
      expect(server.saveBodies, hasLength(1));
      expect(server.saveBodies.single['language'], 'en');
      expect(server.saveBodies.single['appLanguage'], 'en');
      expect(server.saveBodies.single['expectedVersion'], 3);
      expect(server.app, 'en');
      expect(server.account, 'en');
    });

    test('a choice made before sign-in goes the same way', () async {
      final server = _Server();
      final app = _app(server);
      await app.language.load(config: SeedRiderConfigRepository());
      await app.language.choose('en');
      await app.profile.hydrateWithLanguage(app.language);
      await _settle();
      expect(server.saveBodies.single['language'], 'en');
      expect(server.saveBodies.single['appLanguage'], 'en');
      expect(server.app, 'en');
      expect(server.reports, isEmpty, reason: 'the save said it already');
    });

    test('a new name: the account keeps its language, the app the one it '
        'shows', () async {
      final server = _Server(app: 'fr');
      final app = _app(server);
      await _start(app);
      await app.profile.update(app.profile.profile.copyWith(name: 'Sara B'));
      await _settle();
      expect(server.saveBodies.single['language'], 'sv');
      expect(server.saveBodies.single['appLanguage'], 'fr');
      expect(server.account, 'sv');
      expect(server.app, 'fr');
      expect(server.reports, isEmpty);
    });

    test('never to an older server', () async {
      final server = _Server(old: true);
      final app = _app(server);
      await _start(app);
      await app.language.choose('en');
      await app.profile.update(app.profile.profile.copyWith(language: 'en'));
      await _settle();
      expect(server.saveBodies.single['language'], 'en');
      expect(server.saveBodies.single.keys, isNot(contains('appLanguage')));
      expect(server.reports, isEmpty);
    });
  });

  test('a booking reads the wallet text through the same wait', () {
    final app = AppScope.instance;
    expect(
      identical(
        BookingController().walletAgreements,
        (app as dynamic).walletAgreements,
      ),
      isTrue,
    );
  });

  group('a text to agree to is asked for after a report on its way', () {
    for (final (name, call, ask)
        in <(String, String, Future<void> Function(AppScope))>[
          ('card', 'card text', (app) => app.cardSetup.start()),
          (
            'wallet',
            'wallet text',
            (app) =>
                ((app as dynamic).walletAgreements as WalletAgreementRepository)
                    .read(method: 'apple_pay', zoneId: 'Z001'),
          ),
        ]) {
      test('$name: after the report', () async {
        final server = _Server(app: 'fr');
        final app = _app(server);
        await _start(app);
        server.gate = Completer<void>();
        await app.language.choose('en');
        await _settle();
        final asked = ask(app);
        await _settle();
        expect(server.calls, isNot(contains(call)));
        server.gate!.complete();
        await asked;
        expect(server.calls.last, call);
        expect(server.app, 'en');
      });

      test('$name: asked anyway when the report takes long', () async {
        final server = _Server(app: 'fr');
        final app = _app(server);
        await _start(app);
        server.gate = Completer<void>();
        await app.language.choose('en');
        await _settle();
        await ask(app).timeout(const Duration(seconds: 5));
        expect(server.calls, contains(call));
        server.gate!.complete();
        await _settle();
      });

      test('$name: at once when nothing is on its way', () async {
        final server = _Server(app: 'fr');
        final app = _app(server);
        await _start(app);
        await ask(app).timeout(const Duration(milliseconds: 500));
        expect(server.calls.last, call);
      });
    }
  });
}

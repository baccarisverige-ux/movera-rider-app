import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// True when [pin] stands anywhere in the saved [state] as a value of its
/// own: the PIN field, a name, a number, a key or a word in a text. The same
/// four digits inside a longer number or a time stamp are chance, no PIN
/// (2026-12-24: 5069 in pin_1798151050694784).
bool keepsPin(String state, String pin) {
  final own = RegExp('(?<!\\d)${RegExp.escape(pin)}(?!\\d)');
  bool found(Object? value) => switch (value) {
    final Map<String, dynamic> map =>
      map.keys.any(found) || map.values.any(found),
    final List<dynamic> list => list.any(found),
    final String text when DateTime.tryParse(text) != null => text == pin,
    _ => own.hasMatch('$value'),
  };
  return found(jsonDecode(state));
}

/// PR-9 follow-up to FLOW-9: the demo Safety mock keeps its state in memory
/// and in `movera_safety_demo_v1`. Sign-out must clear both, so the next
/// rider on the device never gets the previous rider's PIN, contacts or
/// settings back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetSafetyMockForProcess();
    await AppScope.instance.tokens.clear();
  });

  // The demo transport: one process-level Safety mock that saves itself.
  final client = InProcessMockClient(persistSafety: true);
  SafetyStore launch() => SafetyStore(
    local: PreferencesSafetyLocalDataSource(memoryOnly: true),
    remote: ApiSafetyRemoteDataSource(ApiClient(client: client)),
  );

  Future<String?> savedDemoState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString(SafetyMockApi.storageKey);
  }

  test('sign-out: the next rider sees none of the old Safety data', () async {
    final riderA = launch();
    await riderA.load();
    await riderA.createContact(name: 'Kim', phone: '0701234567');
    await riderA.patchPreferences(
      riderA.preferences.copyWith(pinRequired: true),
    );
    final oldPin = riderA.pin.pin;
    expect(oldPin, isNotEmpty);
    final before = (await savedDemoState())!;
    expect(before, contains('Kim'));
    expect(keepsPin(before, oldPin), isTrue, reason: 'the check sees it');

    await AppScope.instance.tokens.save(access: 'a', refresh: 'b');
    await AppScope.instance.auth.signOut();

    // The saved demo state is gone and nothing in memory writes it back.
    expect(await savedDemoState(), isNull);
    expect(client.safety.contacts, isEmpty);
    expect(client.safety.preferences['pinRequired'], isFalse);

    final riderB = launch();
    await riderB.load();
    expect(riderB.contacts, isEmpty);
    expect(riderB.preferences.pinRequired, isFalse);
    expect(riderB.pin.pin, isNot(oldPin));
    final saved = await savedDemoState();
    expect(saved, isNot(contains('Kim')));
    expect(jsonDecode(saved!)['pin']['pin'], isNot(oldPin));
    expect(keepsPin(saved, oldPin), isFalse, reason: '$oldPin in $saved');
  });

  test('the check: an own value is found, digits in a time stamp are not', () {
    // The state of the run that failed by chance on 2026-12-24.
    String state({String pin = '4320', Object? extra}) => jsonEncode({
      'pin': {
        'pinId': 'pin_1798151050694784',
        'pin': pin,
        'rotatedAt': '2026-12-24T22:24:10.694784Z',
      },
      'contacts': [
        {'name': 'Kim', 'note': extra},
      ],
    });
    expect(state(), contains('5069'), reason: 'the old check failed here');
    expect(keepsPin(state(), '5069'), isFalse);
    expect(keepsPin(state(), '2026'), isFalse);
    expect(keepsPin(state(pin: '5069'), '5069'), isTrue);
    for (final left in ['5069', 5069, 'my PIN is 5069.', 'pin_5069']) {
      expect(keepsPin(state(extra: left), '5069'), isTrue, reason: '$left');
    }
    expect(keepsPin(state(extra: {'5069': true}), '5069'), isTrue);
  });

  test(
    'a save already under way when the rider signs out is dropped',
    () async {
      final mock = client.safety;
      mock.contacts.add({'id': 'ec_old', 'name': 'Kim'});
      final pending = mock.persist();
      mock.reset();
      await pending;
      expect(await savedDemoState(), isNull);
    },
  );

  test('defaults after reset are the same as a fresh mock', () {
    final mock = SafetyMockApi()
      ..preferences['tripShareEnabled'] = true
      ..rideCheck = {'enabled': true}
      ..reset();
    final fresh = SafetyMockApi();
    expect(mock.preferences, fresh.preferences);
    expect(mock.rideCheck, fresh.rideCheck);
    expect(mock.contacts, isEmpty);
  });
}

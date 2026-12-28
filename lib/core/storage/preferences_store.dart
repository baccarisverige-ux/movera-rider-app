import 'package:movera_rider/core/storage/rider_keys.dart';
import 'package:movera_rider/core/storage/run_trust.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-sensitive settings only. Tokens never go here.
///
/// In a run whose phone data is not trusted ([RunTrust.phoneData]) every
/// rider key ([RiderKeys]) is read from and written to that run's memory
/// only: nothing another rider left is shown or sent, and nothing of theirs
/// is overwritten or deleted.
class PreferencesStore {
  PreferencesStore(this._prefs) : _asSaved = false;
  PreferencesStore._asSaved(this._prefs) : _asSaved = true;

  final SharedPreferences _prefs;
  final bool _asSaved;

  static Future<PreferencesStore> load() async {
    return PreferencesStore(await SharedPreferences.getInstance());
  }

  /// What is really saved, trusted or not: for the owner check and the wipe
  /// (`UserDataWipe`) and the terms tick (`TermsTickStore`) only.
  static Future<PreferencesStore> loadAsSaved() async =>
      PreferencesStore._asSaved(await SharedPreferences.getInstance());

  bool get _hides => !_asSaved && !RunTrust.phoneData;
  bool _hidden(String key) => _hides && RiderKeys.isRiders(key);

  T? _read<T>(String key, T? Function(String key) saved) {
    if (!_hidden(key)) return saved(key);
    final value = RunTrust.runOnly[key];
    return value is T ? value : null;
  }

  Future<void> _write<T extends Object>(
    String key,
    T value,
    Future<bool> Function(String key, T value) save,
  ) async {
    if (_hidden(key)) {
      RunTrust.runOnly[key] = value;
    } else {
      await save(key, value);
    }
  }

  Future<void> setString(String key, String value) =>
      _write(key, value, _prefs.setString);
  String? getString(String key) => _read(key, _prefs.getString);
  Future<void> setDouble(String key, double value) =>
      _write(key, value, _prefs.setDouble);
  double? getDouble(String key) => _read(key, _prefs.getDouble);
  Future<void> setStringList(String key, List<String> value) =>
      _write(key, value, _prefs.setStringList);
  List<String>? getStringList(String key) => _read(key, _prefs.getStringList);
  Future<void> setInt(String key, int value) =>
      _write(key, value, _prefs.setInt);
  int? getInt(String key) => _read(key, _prefs.getInt);
  Future<void> setBool(String key, bool value) =>
      _write(key, value, _prefs.setBool);
  bool? getBool(String key) => _read(key, _prefs.getBool);

  /// False when the platform did not remove [key].
  Future<bool> remove(String key) async {
    if (!_hidden(key)) return _prefs.remove(key);
    RunTrust.runOnly.remove(key);
    return true;
  }

  /// Reads the platform's store again (what is really saved).
  Future<void> reload() => _prefs.reload();
  Set<String> getKeys() => _hides
      ? {
          ..._prefs.getKeys().where((key) => !RiderKeys.isRiders(key)),
          ...RunTrust.runOnly.keys,
        }
      : _prefs.getKeys();
}

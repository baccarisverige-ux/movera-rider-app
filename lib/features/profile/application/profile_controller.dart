import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/profile/application/app_language_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/domain/rider_profile_repository.dart';

class ProfileController extends ChangeNotifier {
  ProfileController({RiderProfileRepository? store})
    : _store = store ?? ProfileRepository();

  final RiderProfileRepository _store;

  /// The repository behind this controller, for the composition guard.
  RiderProfileRepository get repository => _store;

  RiderProfileData get profile => _store.current;

  String displayName() => _store.displayName();

  AppLanguageController? _shown;

  /// From now on the server hears which language the app shows
  /// (`Rider.appLanguage`): once the profile is read, and at every change.
  void reportLanguageOf(AppLanguageController language) {
    _shown?.removeListener(_languageChanged);
    _shown = language..addListener(_languageChanged);
  }

  void _languageChanged() => unawaited(_onTheWay(_reportLanguage()));

  Future<void> _reportLanguage() async {
    final store = _store;
    final language = _shown;
    // Before the saved language is read the app shows only a guess.
    if (store is! SyncedProfileRepository || language?.applied != true) return;
    await store.reportAppLanguage(() => language!.code);
  }

  /// Reads of the profile and reports that have not ended yet.
  final Set<Future<void>> _running = {};

  Future<void> _onTheWay(Future<void> work) {
    _running.add(work);
    return work.whenComplete(() => _running.remove(work));
  }

  /// Before a text the rider agrees to is asked for: the server answers it
  /// in the language it knows, so a report on its way goes first. Never
  /// longer than [limit], and at once when nothing is on its way.
  Future<void> languageReported({
    Duration limit = const Duration(seconds: 2),
  }) async {
    if (_running.isEmpty) return;
    try {
      await Future.wait([..._running]).timeout(limit);
    } catch (_) {
      // Too slow or failed: the text is asked for anyway.
    }
  }

  Future<void> hydrate() => _onTheWay(_hydrateThenReport());

  Future<void> _hydrateThenReport() async {
    await _hydrate();
    await _reportLanguage();
  }

  Future<void> _hydrate() async {
    await _store.hydrate();
    notifyListeners();
  }

  /// Job 19 (D11): the block screen reads the level again (see
  /// [SyncedProfileRepository.readLevel]); a device-only profile has none.
  Future<void> readLevel() async {
    final store = _store;
    if (store is! SyncedProfileRepository) return;
    await store.readLevel();
    notifyListeners();
  }

  /// [hydrate] at sign-in, then the server profile takes the language the
  /// app speaks, so the server speaks to the rider in it: a language picked
  /// on Sign in, which could not be saved without a session (rider-r5-42),
  /// or, without a choice on this device, the zone's default (rider-r5-41,
  /// the device's language wins as in Account).
  Future<void> hydrateWithLanguage(AppLanguageController language) =>
      _onTheWay(_hydrateWithLanguage(language));

  Future<void> _hydrateWithLanguage(AppLanguageController language) async {
    await _hydrate();
    await _takeLanguage(language);
    // Last: the account's language may have become the one that is shown.
    await _reportLanguage();
  }

  Future<void> _takeLanguage(AppLanguageController language) async {
    final store = _store;
    if (store is SyncedProfileRepository && !store.serverKnown) return;
    // Deep-fix 2026-11-02 "the rider app follows the account language":
    // with no choice made on this phone, the account's language (set on
    // another phone, or by Movera) is the app's language, not overwritten.
    if (store is SyncedProfileRepository && language.choice == null) {
      final account = store.accountLanguage;
      if (account != null) {
        language.useAccount(account);
        return;
      }
    }
    final code = language.code;
    if (profile.language == code) return;
    try {
      await update(profile.copyWith(language: code));
    } catch (error) {
      AppLog.warning(
        'language.profile_save_failed',
        extra: {'error': '$error'},
      );
    }
  }

  /// rider-u148: the device copy now, the server copy when it arrives, so a
  /// slow network does not hold up the app.
  Future<void> hydrateLocalThenServer() async {
    await _store.hydrateLocal();
    notifyListeners();
    unawaited(hydrate());
  }

  /// Drops the in-memory profile at the end of a rider's session.
  void clearLocal() {
    _store.clearLocal();
    notifyListeners();
  }

  /// Throws when the save failed or the server refused it (rider-u150);
  /// listeners hear about the profile either way.
  ///
  /// rider-u154: the repository takes the change on the device before it
  /// waits on the server, so listeners hear about it at once too: a switch
  /// moves when it is tapped, and the next change starts from this one.
  Future<void> update(RiderProfileData next) async {
    final store = _store;
    final unread = store is SyncedProfileRepository && !store.serverKnown;
    final saving = _store.save(next);
    notifyListeners();
    try {
      await saving;
    } finally {
      notifyListeners();
      // This save was the first to read the profile (a start offline).
      if (unread) _languageChanged();
    }
  }
}

import 'dart:convert';

import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/core/storage/run_trust.dart';

/// The terms box ticked on the sign-in page: which terms the rider could
/// open there at that moment, and when.
class TermsTick {
  const TermsTick({
    required this.country,
    required this.version,
    required this.at,
    this.key,
    this.account,
  });

  final String country;
  final int version;
  final DateTime at;

  /// The request key of `POST /account/legal/accept`, the same every time
  /// this record is sent.
  final String? key;

  /// Who ticked (the account's fingerprint); null until signed in.
  final String? account;

  TermsTick of(String account, String key) => TermsTick(
    country: country,
    version: version,
    at: at,
    key: key,
    account: account,
  );

  static TermsTick? decode(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final country = json['country'], version = json['version'];
      final at = DateTime.tryParse('${json['at']}');
      if (country is! String || version is! int || at == null) return null;
      return TermsTick(
        country: country,
        version: version,
        at: at,
        key: json['key'] as String?,
        account: json['account'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode({
    'country': country,
    'version': version,
    'at': at.toUtc().toIso8601String(),
    if (key != null) 'key': key,
    if (account != null) 'account': account,
  });
}

/// The ticks on this phone. Written before sign-in ends, given to the
/// account that signs in, and kept until the server has it.
///
/// A sign-out does not remove an unsent one (it is the proof of that
/// account's yes); another account signing in here does. Only the account's
/// fingerprint is stored. One write at a time, in order; never throws.
///
/// Always what is really saved: this run's own memory ([RunTrust.runOnly])
/// is emptied by a sign-in, and the tick with it. In a run whose phone data
/// is not trusted only [ticked] works: no record is given to an account,
/// read or changed, so a later run still has it.
abstract final class TermsTickStore {
  /// Ticked on the sign-in page, nobody signed in yet.
  static const tickedKey = 'movera_terms_ticked_v1';

  /// The signed-in account's record the server does not have yet.
  static const keptKey = 'movera_terms_kept_v1';

  /// `account|country|version` the server has: never sent again.
  static const sentKey = 'movera_terms_sent_v1';
  static const keys = {tickedKey, keptKey, sentKey};
  static const _maxSent = 20;

  /// The write under way; null when idle.
  static Future<void>? _last;

  static Future<T?> _run<T>(Future<T?> Function(PreferencesStore) body) {
    final before = _last;
    late final Future<T?> done;
    done = () async {
      if (before != null) await before;
      try {
        return await body(await PreferencesStore.loadAsSaved());
      } catch (error) {
        AppLog.warning(
          'terms_tick.storage_failed',
          extra: {'error': error.runtimeType.toString()},
        );
        return null;
      } finally {
        if (identical(_last, done)) _last = null;
      }
    }();
    return _last = done;
  }

  static Future<void> _write(Future<void> Function(PreferencesStore) body) =>
      _run<bool>((prefs) async {
        await body(prefs);
        return true;
      });

  /// A sign-in starts with this tick; null (no terms could be opened, or a
  /// sign-in without the box) forgets one left by an earlier try.
  static Future<void> ticked(TermsTick? tick) => _write((prefs) async {
    if (tick != null) {
      await prefs.setString(tickedKey, tick.encode());
    } else if (prefs.getString(tickedKey) != null) {
      await prefs.remove(tickedKey);
    }
  });

  /// [account] signed in: the tick is theirs, and an unsent record of
  /// another account goes.
  static Future<void> claim(String account, String Function() newKey) =>
      _write((prefs) async {
        if (!RunTrust.phoneData) return;
        final tick = TermsTick.decode(prefs.getString(tickedKey));
        final kept = TermsTick.decode(prefs.getString(keptKey));
        if (tick != null && !_isSent(prefs, account, tick)) {
          final same =
              kept?.account == account &&
              kept?.country == tick.country &&
              kept?.version == tick.version;
          if (!same) {
            await prefs.setString(keptKey, tick.of(account, newKey()).encode());
          }
        } else if (kept != null && kept.account != account) {
          await prefs.remove(keptKey);
        }
        if (prefs.getString(tickedKey) != null) await prefs.remove(tickedKey);
      });

  /// What [account] still has to send.
  static Future<TermsTick?> unsentOf(String account) => _run((prefs) async {
    if (!RunTrust.phoneData) return null;
    final kept = TermsTick.decode(prefs.getString(keptKey));
    return kept?.account == account ? kept : null;
  });

  /// The server has [version] of [country] for [account] ([sent]), or will
  /// never take it (a newer version is live).
  static Future<void> settled(
    String account,
    String country,
    int version, {
    required bool sent,
  }) => _write((prefs) async {
    if (!RunTrust.phoneData) return;
    if (sent) {
      final mark = _mark(account, country, version);
      final marks = [...?prefs.getStringList(sentKey)]..remove(mark);
      marks.add(mark);
      if (marks.length > _maxSent) {
        marks.removeRange(0, marks.length - _maxSent);
      }
      await prefs.setStringList(sentKey, marks);
    }
    final kept = TermsTick.decode(prefs.getString(keptKey));
    if (kept != null &&
        kept.account == account &&
        kept.country == country &&
        kept.version <= version) {
      await prefs.remove(keptKey);
    }
  });

  static String _mark(String account, String country, int version) =>
      '$account|$country|$version';

  static bool _isSent(PreferencesStore prefs, String account, TermsTick tick) =>
      prefs
          .getStringList(sentKey)
          ?.contains(_mark(account, tick.country, tick.version)) ??
      false;
}

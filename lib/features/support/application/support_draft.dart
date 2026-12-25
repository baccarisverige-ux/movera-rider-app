import 'dart:async';
import 'dart:convert';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/support/domain/support.dart';

/// Job 19: the words of a message whose topic turned out to be closed, so
/// they are there again on the next topic the rider picks. In memory only,
/// for one message, and gone at sign-out.
///
/// SC-9 (owner 2026-12-24 "track each kind"): the words written in each
/// support chat are also kept on the phone, per chat ([read], [write]), so
/// they are there again when the page or the app was closed. They go after
/// sending (the chat writes an empty text) and at sign-out: the key starts
/// with `movera_`, so UserDataWipe removes it, and [clear] forgets the
/// memory copy.
abstract final class SupportDraft {
  static String _text = '';

  /// Where the kept chats are, as one JSON map chat -> words.
  static const storeKey = 'movera_support_drafts_v1';

  static Map<String, String>? _chats;

  /// The ride of that message: chosen already for the next topic (owner
  /// 2026-12-25). It goes with the words, never alone.
  static SupportRide? _ride;

  static void keep(String text, {SupportRide? ride}) {
    _text = text;
    _ride = text.trim().isEmpty ? null : ride;
  }

  /// The kept ride, once.
  static SupportRide? takeRide() {
    final ride = _ride;
    _ride = null;
    return ride;
  }

  /// The kept words, once.
  static String take() {
    final text = _text;
    _text = '';
    _ride = null;
    return text;
  }

  static void clear() {
    _text = '';
    _ride = null;
    _chats = null;
  }

  /// For tests: the app closed (memory gone, the phone's store kept).
  static void forgetMemory() => _chats = null;

  /// A reply on ticket [id].
  static String ticketChat(String id) => 'ticket:$id';

  /// The comment on the support under the finished ticket [id].
  static String ratingChat(String id) => 'rating:$id';

  /// A new message on [kind] (topic, problem or help), about [tripId].
  static String newChat(String kind, String? tripId) =>
      'new:$kind:${tripId ?? '-'}';

  static Future<Map<String, String>> _load() async {
    final known = _chats;
    if (known != null) return known;
    final store = await PreferencesStore.load();
    final raw = store.getString(storeKey);
    final chats = <String, String>{};
    if (raw != null) {
      try {
        final map = jsonDecode(raw);
        if (map is Map) {
          for (final entry in map.entries) {
            final text = entry.value;
            if (text is String && text.isNotEmpty) {
              chats['${entry.key}'] = text;
            }
          }
        }
      } catch (_) {
        // Words that cannot be read are no words: the box starts empty.
      }
    }
    return _chats ??= chats;
  }

  /// The words kept for [chat]; empty when none.
  static Future<String> read(String chat) async {
    try {
      return (await _load())[chat] ?? '';
    } catch (error) {
      _failed(error);
      return '';
    }
  }

  /// The phone's store does not answer: writing and sending go on.
  static void _failed(Object error) =>
      AppLog.warning('support.draft_store_failed', extra: {'error': '$error'});

  /// Keeps [text] for [chat]; an empty text forgets the chat.
  static Future<void> write(String chat, String text) async {
    try {
      await _write(chat, text);
    } catch (error) {
      _failed(error);
    }
  }

  static Future<void> _write(String chat, String text) async {
    final chats = await _load();
    if (text.trim().isEmpty) {
      if (chats.remove(chat) == null) return;
    } else {
      if (chats[chat] == text) return;
      chats[chat] = text;
    }
    final store = await PreferencesStore.load();
    if (chats.isEmpty) {
      await store.remove(storeKey);
    } else {
      await store.setString(storeKey, jsonEncode(chats));
    }
  }

  /// `POST /support/tickets` on a topic that is off (contract
  /// supportDesk.topics: 400, reason topic_off).
  static bool isTopicClosed(Object error) =>
      error is ApiError && error.detail == 'topic_off';
}

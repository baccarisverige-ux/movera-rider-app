import 'package:movera_rider/core/api/api_error.dart';

/// Job 19: the words of a message whose topic turned out to be closed, so
/// they are there again on the next topic the rider picks. In memory only,
/// for one message, and gone at sign-out.
abstract final class SupportDraft {
  static String _text = '';

  static void keep(String text) => _text = text;

  /// The kept words, once.
  static String take() {
    final text = _text;
    _text = '';
    return text;
  }

  static void clear() => _text = '';

  /// `POST /support/tickets` on a topic that is off (contract
  /// supportDesk.topics: 400, reason topic_off).
  static bool isTopicClosed(Object error) =>
      error is ApiError && error.detail == 'topic_off';
}

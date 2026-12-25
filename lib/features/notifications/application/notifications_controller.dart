import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';

class NotificationsController {
  NotificationsController({
    NotificationsRepository? store,
    Future<Map<String, dynamic>> Function(String path)? fetch,
  }) : _store = store ?? NotificationsRepository.shared,
       _fetch = fetch;

  final NotificationsRepository _store;
  final Future<Map<String, dynamic>> Function(String path)? _fetch;

  static const _pageRows = 50;
  static const serverPath = '/api/v1/notifications?limit=$_pageRows';

  /// The pages after the first: the most the server gives at once, so that
  /// many ride moments cost few calls.
  static const _nextPath = '/api/v1/notifications?limit=200';

  /// The most pages read for one opening: 650 rows.
  static const _maxPages = 4;

  /// v0.18.14: the server's list, in the account's language (refund
  /// notices included). Keeps the feed as it is when the server cannot
  /// answer, and says so with false.
  ///
  /// Rows the page does not show (ride moments) take places in the server's
  /// pages: it reads on until one page's worth is shown or the list ends.
  Future<bool> refreshFromServer() async {
    final fetch = _fetch;
    if (fetch == null) return true;
    // A list asked before a sign-out is not the next rider's.
    final signIn = _store.signIn;
    try {
      var path = serverPath;
      Object? cursor;
      var shown = 0;
      for (var pages = 0; pages < _maxPages; pages++) {
        final page = await fetch(path);
        shown += _store.syncServer(page, signIn: signIn);
        final next = page['nextCursor'];
        if (shown >= _pageRows ||
            signIn != _store.signIn ||
            next is! String ||
            next.isEmpty ||
            next == cursor) {
          break;
        }
        cursor = next;
        path = '$_nextPath&cursor=${Uri.encodeQueryComponent(next)}';
      }
      return true;
    } catch (_) {
      // Saved / kept as it is: the next read shows the server's state.
      return false;
    }
  }

  List<AppNotification> feed() => _store.all();

  Stream<List<AppNotification>> watch() => _store.watch();

  /// See [NotificationsRepository.dayLabel].
  String dayLabel(DateTime at) => _store.dayLabel(at);

  String dayOf(DateTime at) => _store.dayOf(at);

  void ingest(PushPayload payload, {required bool read}) {
    _store.ingest(payload, read: read);
  }

  void markRead(String? messageId) => _store.markRead(messageId);
}

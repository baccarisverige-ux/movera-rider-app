import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';

/// A stand-in support server for the plan job 19 tests (fake data only).
class SupportServer {
  final List<http.Request> requests = [];

  /// Answers a POST; null: the normal answer.
  Future<http.Response?> Function(http.Request request)? onPost;

  /// Looks at every request first; null: the normal answer.
  http.Response? Function(http.Request request)? guard;

  /// Answers the topics; null: the normal answer.
  Future<http.Response> Function()? onTopics;

  /// Status of every ticket, and the messages each one has.
  String status = 'open';
  final Map<String, List<Map<String, Object?>>> messages = {};

  /// The rider's own answer about the support, and the unread mark.
  Map<String, Object?>? feedback;
  bool unread = false;

  /// When true a read (GET) fails.
  bool readsFail = false;

  late final ApiClient api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.staging.movera.example',
    ),
    client: MockClient(_answer),
  );

  void install() => SupportTicketRepository.debugApi = api;

  List<http.Request> get posts => [
    for (final r in requests)
      if (r.method == 'POST') r,
  ];

  List<String?> get keys => [
    for (final r in posts) r.headers['Idempotency-Key'],
  ];

  Map<String, dynamic> bodyOf(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  Map<String, Object?> ticket(String id) => {
    'ticketId': id,
    'subject': 'Subject $id',
    'category': 'help',
    'status': status,
    'updatedAt': '2026-12-22T10:00:00Z',
    'messages': messages[id] ?? const [],
    'feedback': ?feedback,
    if (unread) 'unread': true,
  };

  void say(String id, String text) => (messages[id] ??= []).add({
    'messageId': 'm${messages[id]!.length}',
    'from': 'support',
    'text': text,
    'at': '2026-12-22T10:00:00Z',
  });

  /// An automatic message; `support_took` carries the first name.
  void auto(String id, String kind, String text, {String? name}) =>
      (messages[id] ??= []).add({
        'messageId': 'm${messages[id]!.length}',
        'from': 'support',
        'text': text,
        'at': '2026-12-22T10:00:00Z',
        'auto': kind,
        'supportName': ?name,
      });

  static http.Response refuse(int code, String error, String reason) =>
      http.Response(
        jsonEncode({'code': error, 'message': reason, 'reason': reason}),
        code,
      );

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final stopped = guard?.call(request);
    if (stopped != null) return stopped;
    if (request.method == 'POST') {
      return await onPost?.call(request) ??
          http.Response(jsonEncode(ticket('tkt_1')), 201);
    }
    if (readsFail) return http.Response('{}', 503);
    final path = request.url.path;
    if (path.endsWith('/support/topics')) {
      if (onTopics case final answer?) return answer();
      return http.Response(
        jsonEncode({'country': 'SE', 'topics': supportTopics}),
        200,
      );
    }
    if (path.endsWith('/support/tickets')) {
      return http.Response(
        jsonEncode({
          'items': [ticket('tkt_1')],
          'nextCursor': null,
        }),
        200,
      );
    }
    return http.Response(jsonEncode(ticket(path.split('/').last)), 200);
  }
}

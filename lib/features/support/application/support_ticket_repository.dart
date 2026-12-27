import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/mutation_attempt.dart';
import 'package:movera_rider/features/support/application/support_ai.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';

/// One message on a support ticket (contract v0.9.0 `TicketMessage`).
class SupportTicketMessage {
  const SupportTicketMessage({
    required this.from,
    required this.text,
    required this.at,
    this.adminName,
    this.supportName,
    this.auto,
  });

  /// `rider` or `support`.
  final String from;
  final String text;
  final DateTime at;
  final String? adminName;

  /// v0.18.15 (owner QO-2 "Agent first name"): the answering admin's first
  /// name only; never an e-mail.
  final String? supportName;

  /// v0.18.231: an automatic message, by its kind (`finished`, …).
  final String? auto;

  bool get fromSupport => from == 'support';

  /// v0.18.305 (`supportDesk.joinedLine`): says who came into the chat; not
  /// somebody's words.
  bool get isJoinedLine => auto == 'support_joined';

  /// v0.18.323 (`supportDesk.aiFirst`): the AI's words, or its line when a
  /// person takes over. [supportName] is then the AI's, no person's.
  bool get isAi => auto == 'ai' || auto == 'ai_handed';

  static SupportTicketMessage fromJson(Map<String, dynamic> json) =>
      SupportTicketMessage(
        from: json['from']?.toString() ?? '',
        text: json['text']?.toString() ?? '',
        at: DateTime.tryParse(json['at']?.toString() ?? '') ?? DateTime(0),
        adminName: json['adminName']?.toString(),
        supportName: json['supportName']?.toString(),
        auto: json['auto']?.toString(),
      );
}

/// A rider's own support ticket (contract v0.9.0 `SupportTicket`).
class SupportTicketView {
  const SupportTicketView({
    required this.id,
    required this.subject,
    required this.category,
    required this.status,
    required this.updatedAt,
    this.tripId,
    this.messages = const <SupportTicketMessage>[],
    this.feedback,
    this.unread = false,
    this.lastMessageAt,
    this.lastMessage,
    this.aiState,
  });

  final String id;
  final String subject;
  final String category;

  /// `open`, `pending`, `resolved` or `closed`.
  final String status;
  final DateTime updatedAt;
  final String? tripId;
  final List<SupportTicketMessage> messages;

  /// The rider's comment after the ticket was finished; empty when only
  /// stars were given (v0.18.231), null when nothing was given yet.
  final String? feedback;

  /// v0.18.231: Movera wrote since the rider last opened the ticket.
  final bool unread;

  /// When the newest message was written; null when the server names none.
  final DateTime? lastMessageAt;

  /// v0.18.268 (`supportDesk.lastWords`): the newest message, in the list;
  /// null from an older server.
  final SupportTicketMessage? lastMessage;

  /// v0.18.323: how far the AI is. Null, or a word this app does not know: a
  /// chat with people, as without an AI.
  final String? aiState;

  static const _aiHas = {'thinking', 'talking', 'asked', 'offered'};

  /// The AI has the conversation.
  bool get withAi => !isClosed && _aiHas.contains(aiState);

  /// The AI writes its answer now.
  bool get aiWrites => !isClosed && aiState == 'thinking';

  /// The question that is open for Yes and No.
  SupportQuestion? get question => isClosed
      ? null
      : switch (aiState) {
          'asked' => SupportQuestion.solved,
          'offered' => SupportQuestion.person,
          _ => null,
        };

  /// The AI's name, from its newest message; null before its first.
  String? get aiName {
    final said = messages.reversed
        .where((message) => message.isAi)
        .map((message) => message.supportName?.trim() ?? '')
        .where((name) => name.isNotEmpty);
    return said.firstOrNull;
  }

  /// What the two wrote: [messages] without the lines of who joined.
  Iterable<SupportTicketMessage> get spoken =>
      messages.where((m) => !m.isJoinedLine);

  /// Whether the chat ends with the automatic "finished" message.
  bool get saysFinished => messages.any((m) => m.auto == 'finished');

  /// Owner 2026-11-02 "Can't write": takes no more messages.
  bool get isClosed => status == 'closed' || status == 'resolved';

  SupportTicketView withStatus(String status) => SupportTicketView(
    id: id,
    subject: subject,
    category: category,
    status: status,
    updatedAt: updatedAt,
    tripId: tripId,
    messages: messages,
    feedback: feedback,
    unread: unread,
    lastMessageAt: lastMessageAt,
    lastMessage: lastMessage,
    aiState: aiState,
  );

  /// The rider's own [text] when the server's answer brings no message.
  SupportTicketView withFirstMessage(String text) => messages.isNotEmpty
      ? this
      : SupportTicketView(
          id: id,
          subject: subject,
          category: category,
          status: status,
          updatedAt: updatedAt,
          tripId: tripId,
          messages: [
            SupportTicketMessage.fromJson({'from': 'rider', 'text': text}),
          ],
          feedback: feedback,
          unread: unread,
          lastMessageAt: lastMessageAt,
          lastMessage: lastMessage,
          aiState: aiState,
        );

  static SupportTicketView fromJson(
    Map<String, dynamic> json,
  ) => SupportTicketView(
    id: json['ticketId']?.toString() ?? '',
    subject: json['subject']?.toString() ?? '',
    category: json['category']?.toString() ?? '',
    status: json['status']?.toString() ?? 'open',
    updatedAt:
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime(0),
    tripId: json['tripId']?.toString(),
    feedback: switch (json['feedback']) {
      final Map<dynamic, dynamic> given => given['text']?.toString() ?? '',
      _ => null,
    },
    unread: json['unread'] == true,
    aiState: json['aiState']?.toString(),
    lastMessageAt: DateTime.tryParse(json['lastMessageAt']?.toString() ?? ''),
    lastMessage: switch (json['lastMessage']) {
      final Map<dynamic, dynamic> last => SupportTicketMessage.fromJson(
        Map<String, dynamic>.from(last),
      ),
      _ => null,
    },
    messages: [
      for (final item in (json['messages'] as List? ?? const []))
        if (item is Map)
          SupportTicketMessage.fromJson(Map<String, dynamic>.from(item)),
    ],
  );
}

/// v0.18.15 (contract.json#supportDesk, owner QO-4): the same seven topics as
/// the driver app; the server says which are on for the rider's country.
const supportTopics = <String>[
  'ride_dispute',
  'help',
  'lost_item',
  'payment',
  'account',
  'safety',
  'other',
];

/// Contract v0.9.0 §16 (owner, 2026-10-27): ride disputes and help requests
/// are support tickets (`POST /support/tickets`); Movera's answer comes back
/// on the ticket (`GET /support/tickets/{ticketId}`).
class SupportTicketRepository {
  SupportTicketRepository({ApiClient? api})
    : _api = api ?? debugApi ?? AppScope.instance.api;

  /// Tests: the server behind every screen that brings no repository.
  @visibleForTesting
  static ApiClient? debugApi;

  final ApiClient _api;
  final MutationAttempt _mutation = MutationAttempt('support-ticket');

  /// Tickets are served by movera-server only (not by the demo transport).
  bool get available => _api.contractWire;

  /// The subject of a ticket: the first line of [text], at most 200 chars.
  static String subjectOf(String text, {required String fallback}) {
    final first = text.trim().split('\n').first.trim();
    final line = first.isEmpty ? fallback : first;
    return line.length <= 200 ? line : line.substring(0, 200);
  }

  /// Contract `TicketRequest.text`: the most the server takes.
  static const maxText = 5000;

  /// This phone's answer to a longer first message; nothing is sent.
  static const tooLong = 'support_text_too_long';

  /// Opens a ticket. [category] is from `contract.json#support.categories`.
  Future<SupportTicketView> open({
    String? tripId,
    required String category,
    required String subject,
    required String text,
  }) async {
    final body = text.trim();
    if (body.isEmpty) throw ArgumentError.value(text, 'text');
    if (!available) throw const RideDisputeNotServed();
    // Counted as the server does: an emoji is one character.
    if (body.runes.length > maxText) {
      throw const ApiError(code: tooLong, message: 'Over 5000 characters');
    }
    final intent = '${tripId ?? ''}|$category|$body';
    final ticket = await _post(intent, '/api/v1/support/tickets', {
      if (tripId != null && tripId.trim().isNotEmpty) 'tripId': tripId,
      'category': category,
      'subject': subject,
      'text': body,
    });
    // A list below the page shows the new ticket.
    SupportUpdates.ticketAnswered(ticket.id);
    return ticket;
  }

  /// The question is not open any more (409, v0.18.323).
  static const notAsked = 'ticket_not_asked';

  /// The 409 answers after which the same key would never get through.
  static const _refusedFor = {
    'idempotency_key_reused',
    'support_ticket_limit',
    notAsked,
  };

  /// Job 19, N3: one key per written message. A retry after a lost answer
  /// replays it; a request the server refused changed nothing, so the next
  /// try is a new one. The caller keeps this repository as long as the
  /// message is on the screen.
  Future<SupportTicketView> _post(
    String intent,
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final answer = await _api.post(
        path,
        body: body,
        idempotencyKey: _mutation.keyFor(intent),
      );
      _mutation.succeeded(intent);
      return SupportTicketView.fromJson(answer);
    } on ApiError catch (error) {
      final status = error.statusCode ?? 0;
      if (status >= 400 &&
          status < 500 &&
          (status != 409 || _refusedFor.contains(error.detail)) &&
          !error.isRetryable) {
        _mutation.reset();
      }
      rethrow;
    }
  }

  /// The rider's own tickets, newest change first.
  Future<List<SupportTicketView>> mine() async {
    if (!available) return const <SupportTicketView>[];
    final page = await _api.get('/api/v1/support/tickets?limit=50');
    return [
      for (final item in (page['items'] as List? ?? const []))
        if (item is Map)
          SupportTicketView.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// v0.18.15 (owner QO-1, chat-style): the rider writes again on the ticket;
  /// the answer is the ticket with every message.
  Future<SupportTicketView> write(String ticketId, String text) async {
    final body = text.trim();
    if (body.isEmpty) throw ArgumentError.value(text, 'text');
    final intent = 'msg|$ticketId|$body';
    return _post(
      intent,
      '/api/v1/support/tickets/${Uri.encodeComponent(ticketId)}/messages',
      {'text': body},
    );
  }

  /// v0.18.323: Yes or No to the open [question]. The answer is the ticket,
  /// with his choice as his own message.
  Future<SupportTicketView> answer(
    String ticketId,
    SupportQuestion question, {
    required bool yes,
  }) => _post(
    'ans|$ticketId|${question.name}|$yes',
    '/api/v1/support/tickets/${Uri.encodeComponent(ticketId)}/solved',
    {question.name: yes},
  );

  /// v0.18.231 (owner 2026-12-22, replaces "no stars"): 1–5 stars and an
  /// optional comment once the ticket is finished; once for both.
  Future<SupportTicketView> rate(
    String ticketId, {
    required int stars,
    String text = '',
  }) async {
    final body = text.trim();
    final intent = 'fb|$ticketId|$stars|$body';
    return _post(
      intent,
      '/api/v1/support/tickets/${Uri.encodeComponent(ticketId)}/feedback',
      {'stars': stars, if (body.isNotEmpty) 'text': body},
    );
  }

  /// The AI's name when the last answer of [topics] said that it answers
  /// first; only a hint, the ticket's [SupportTicketView.aiState] decides.
  String? aiFirst;

  /// v0.18.15: the topics that are on (contract order); all seven when the
  /// server is older (404) or this is the demo transport. Job 19: any other
  /// failure is thrown, so a closed topic is never offered.
  Future<List<String>> topics() async {
    aiFirst = null;
    if (!available) return supportTopics;
    try {
      final answer = await _api.get('/api/v1/support/topics');
      aiFirst = SupportAi.beforeWriting(answer);
      final on = [
        for (final item in (answer['topics'] as List? ?? const []))
          if (supportTopics.contains(item)) item.toString(),
      ];
      return on.isEmpty ? supportTopics : on;
    } on ApiError catch (error) {
      if (error.statusCode == 404) return supportTopics;
      rethrow;
    }
  }

  /// One ticket with its messages (Movera's answers included).
  Future<SupportTicketView> one(String ticketId) async {
    final json = await _api.get(
      '/api/v1/support/tickets/${Uri.encodeComponent(ticketId)}',
    );
    return SupportTicketView.fromJson(json);
  }
}

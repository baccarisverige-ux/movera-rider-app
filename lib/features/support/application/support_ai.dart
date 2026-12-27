/// The AI that answers first in the support chat (contract 0.18.323
/// `supportDesk.aiFirst`; owner 2026-12-25). It is on or off on the server.
abstract final class SupportAi {
  /// `aiFirst.beforeWriting`: the name in the [answer] of the topics when the
  /// AI answers first if he writes now. Null in every other case, also when
  /// it has another shape: the start without an AI.
  static String? beforeWriting(Map<String, dynamic> answer) {
    final hint = answer['supportAi'];
    if (hint is! Map || hint['answersFirst'] != true) return null;
    final name = hint['name'];
    return name is String && name.trim().isNotEmpty ? name.trim() : null;
  }
}

/// A question the server asks under an answer, open for Yes and No.
enum SupportQuestion {
  /// `asked`: "Is your problem solved?"
  solved,

  /// `offered`: in danger, whether he wants a person.
  person,
}

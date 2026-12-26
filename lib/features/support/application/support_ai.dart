/// The AI that answers first in the support chat (contract 0.18.323
/// `supportDesk.aiFirst`; owner 2026-12-25). It is on or off on the server.
abstract final class SupportAi {
  /// `aiFirst.words.name`, until its first message brings the name.
  static const name = 'Movera AI assistant';

  /// The AI's name before the first message: the start then has its look
  /// (approved picture chat-2-1). Null: the start without an AI. The contract
  /// has no field for it yet, so nothing sets it.
  static String? start;
}

/// A question the server asks under an answer, open for Yes and No.
enum SupportQuestion {
  /// `asked`: "Is your problem solved?"
  solved,

  /// `offered`: in danger, whether he wants a person.
  person,
}

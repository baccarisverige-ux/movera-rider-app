import 'package:flutter/foundation.dart';

/// L-CHAT-PUSH: the rider tapped "New message from {name}". The trip screen
/// of that ride opens its chat, now or as soon as it is built.
class ChatOpenRequest extends ChangeNotifier {
  ChatOpenRequest._();

  static final ChatOpenRequest instance = ChatOpenRequest._();

  /// Older than this the tap is forgotten: a chat never opens by surprise.
  static const keepFor = Duration(seconds: 30);

  String? _rideId;
  DateTime? _at;

  void ask(String rideId) {
    _rideId = rideId.trim();
    _at = DateTime.now();
    notifyListeners();
  }

  /// True once for the ride that was asked for.
  bool take(String? rideId) {
    final at = _at;
    if (at == null || _rideId != rideId?.trim()) return false;
    _rideId = null;
    _at = null;
    return DateTime.now().difference(at) < keepFor;
  }
}

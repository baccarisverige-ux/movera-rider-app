import 'package:flutter/widgets.dart';

/// The scroll of a support chat: it opens at the newest message, follows a
/// new one while the reader is at the end, and stays still when they have
/// scrolled up. For a scroll view that lays out all its messages at once
/// (its length is then exact), never a lazy list.
class NewestMessageScroll extends ScrollController {
  NewestMessageScroll() : super(keepScrollOffset: false);

  /// Whether the chat opens at its end. False with a single message: that
  /// one is read from its beginning, however long it is.
  bool opensAtEnd = true;

  /// While true every longer (or shorter) chat is shown at its end: the app's
  /// own opening messages come one after the other.
  bool followNewest = false;

  /// The reader's own message was sent: show it, also when scrolled up.
  void showNewest() {
    for (final position in positions) {
      if (position is _NewestMessagePosition) position._toEnd = true;
    }
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _NewestMessagePosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    // Flutter may make a new position before the next layout: what was
    // asked of the old one still holds.
    toEnd: oldPosition is _NewestMessagePosition
        ? oldPosition._toEnd
        : opensAtEnd,
    follows: () => followNewest,
  );
}

class _NewestMessagePosition extends ScrollPositionWithSingleContext {
  _NewestMessagePosition({
    required super.physics,
    required super.context,
    required bool toEnd,
    required this.follows,
    super.oldPosition,
  }) : _toEnd = toEnd,
       super(keepScrollOffset: false);

  /// This close to the end counts as being there.
  static const double _near = 24;

  final bool Function() follows;

  bool _toEnd;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // While the view is laid out, before it is painted: no frame shows
    // another place first.
    final longer =
        hasContentDimensions && maxScrollExtent != this.maxScrollExtent;
    if (_toEnd ||
        (longer && (follows() || pixels >= this.maxScrollExtent - _near))) {
      _toEnd = false;
      if (pixels != maxScrollExtent) correctPixels(maxScrollExtent);
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}

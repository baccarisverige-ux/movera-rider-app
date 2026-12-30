import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// Which open pages belong to Support, so that the X of a chat leaves them
/// all: to the page the rider came from.
abstract final class SupportPages {
  static final _of = Expando<bool>();

  /// Called by each page of Support when it is built.
  static void mark(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route != null) _of[route] = true;
  }

  /// The X. (Back is one page back.)
  static void leave(BuildContext context) => Navigator.of(
    context,
  ).popUntil((route) => route.isFirst || _of[route] != true);
}

/// A page of the support chat: the white top bar, [child], and [foot] (the
/// write bar, or the end of a closed conversation).
class SupportChatPage extends StatelessWidget {
  const SupportChatPage({
    super.key,
    this.title,
    this.person,
    this.ai,
    this.writing = false,
    required this.child,
    this.foot,
  });

  /// Null: a conversation, with the picture, the name and the X.
  final String? title;

  /// The first name of who has joined; null: Movera alone.
  final String? person;

  /// The AI's name while it has the conversation; [writing]: its answer.
  final String? ai;
  final bool writing;
  final Widget child;
  final Widget? foot;

  /// The height of the top bar, with the phone's own.
  static double over(BuildContext context) => _Top.over(context);

  @override
  Widget build(BuildContext context) {
    SupportPages.mark(context);
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(1),
              child: Padding(
                padding: EdgeInsets.only(top: _Top.over(context)),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: child),
                      ?foot,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              // Heard first, though it is painted over the page.
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: const OrdinalSortKey(0),
                child: _Top(
                  title: title,
                  person: person,
                  ai: ai,
                  writing: writing,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Top extends StatelessWidget {
  const _Top({
    required this.title,
    required this.person,
    required this.ai,
    required this.writing,
  });

  final String? title;
  final String? person;
  final String? ai;
  final bool writing;

  static const _name = 62 / 3;
  static const _under = 46 / 3;

  /// Larger letters make the bar higher; they are held at 2.0.
  static double _bar(BuildContext context) {
    final words = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 2).scale(1);
    final high = (_name + _under) * words + 20;
    return high > 62 ? high : 62;
  }

  static double over(BuildContext context) =>
      MediaQuery.paddingOf(context).top + _bar(context);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final inset = MediaQuery.paddingOf(context).top;
    final who = ai ?? person;
    final under = ai == null
        ? l.supportMovera
        : writing
        ? l.supportAiWriting
        : l.supportAiAgent;
    return Container(
      height: over(context),
      decoration: BoxDecoration(
        color: Colors.white,
        // A phone without a bar of its own still has the blue at the edge.
        gradient: inset == 0 ? RiderSky.fixed(over(context)) : null,
        boxShadow: const [SupportLook.barShadow],
      ),
      child: Column(
        children: [
          // The light blue of every page, behind the clock only.
          Container(
            height: inset,
            width: double.infinity,
            color: RiderLook.sky,
          ),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 2,
                child: Row(
                  children: [
                    const SizedBox(width: 9),
                    _button(l.back, const RiderBackMark(arrow: true), () {
                      Navigator.maybePop(context);
                    }),
                    const SizedBox(width: 3),
                    if (title == null) ...[
                      SupportPicture(
                        name: who,
                        ai: ai != null,
                        writing: writing,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: MergeSemantics(
                        child: Semantics(
                          header: true,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _line(
                                title ?? who ?? l.supportMovera,
                                SupportLook.text(
                                  50 / 3,
                                  weight: FontWeight.w700,
                                  height: 62 / 50,
                                  letterSpacing: -.27,
                                  color: SupportLook.ink,
                                ),
                              ),
                              if (title == null && who != null)
                                _line(
                                  under,
                                  SupportLook.text(
                                    38 / 3,
                                    height: 46 / 38,
                                    color: ai != null && writing
                                        ? SupportLook.blue
                                        : SupportLook.grey,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (title == null)
                      _button(
                        l.close,
                        const RiderCloseMark(size: 20, width: 2),
                        () => SupportPages.leave(context),
                        key: const ValueKey('support-chat-close'),
                      ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One line, smaller rather than cut.
  Widget _line(String words, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(words, maxLines: 1, style: style),
  );

  Widget _button(
    String label,
    Widget mark,
    VoidCallback onPressed, {
    Key? key,
  }) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: IconButton(
      key: key,
      onPressed: onPressed,
      icon: Semantics(label: label, child: mark),
    ),
  );
}

/// The messages: they stand on the foot, and scroll when they are more than
/// the page.
class SupportMessagesArea extends StatelessWidget {
  const SupportMessagesArea({
    super.key,
    required this.controller,
    required this.children,
  });

  final NewestMessageScroll controller;
  final List<Widget> children;

  static const _above = 16.0;
  static const _below = 44 / 3;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(
        SupportLook.side,
        _above,
        SupportLook.side,
        _below,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (room.maxHeight - _above - _below).clamp(
            0,
            double.infinity,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

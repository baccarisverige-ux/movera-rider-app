import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoScrollbar;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

/// The Wallet tab (owner 2026-12-25, "make movement smoothly"): [top] stays
/// still and only [rows], a list of its own, scrolls under it. Where fewer
/// than three rows would fit (a small phone, large text, a debt card above,
/// the keyboard) the whole page scrolls as one, and [rows] does not.
class WalletActivityScroll extends StatelessWidget {
  const WalletActivityScroll({
    super.key,
    this.pageKey,
    required this.top,
    required this.rows,
  });

  final Key? pageKey;

  /// Down to and with the heading "Wallet activity".
  final Widget top;

  /// A list that takes the height it is given, or all it needs without one.
  final Widget rows;

  /// Three rows of the wallet history at this text size.
  static double leastRoom(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return 3 * (23 + text.scale(14) * 1.21 + text.scale(12) * 1.21);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      key: pageKey,
      child: _TopAndRows(
        room: box.maxHeight,
        least: leastRoom(context),
        top: top,
        rows: rows,
      ),
    ),
  );
}

enum _Part { top, rows }

class _TopAndRows
    extends SlottedMultiChildRenderObjectWidget<_Part, RenderBox> {
  const _TopAndRows({
    required this.room,
    required this.least,
    required this.top,
    required this.rows,
  });

  final double room;
  final double least;
  final Widget top;
  final Widget rows;

  @override
  Iterable<_Part> get slots => _Part.values;

  @override
  Widget childForSlot(_Part slot) => slot == _Part.top ? top : rows;

  @override
  _RenderTopAndRows createRenderObject(BuildContext context) =>
      _RenderTopAndRows(room, least);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTopAndRows renderObject,
  ) => renderObject.set(room, least);
}

class _RenderTopAndRows extends RenderBox
    with SlottedContainerRenderObjectMixin<_Part, RenderBox> {
  _RenderTopAndRows(this._room, this._least);

  double _room;
  double _least;
  void set(double room, double least) {
    if (room == _room && least == _least) return;
    _room = room;
    _least = least;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final width = BoxConstraints.tightFor(width: constraints.maxWidth);
    final top = childForSlot(_Part.top)!..layout(width, parentUsesSize: true);
    final left = _room - top.size.height;
    final fixed = left.isFinite && left >= _least;
    final rows = childForSlot(_Part.rows)!
      ..layout(
        // Exactly the room left: a move of the rows then stays inside them,
        // and nothing above is laid out or drawn again.
        width.copyWith(
          minHeight: fixed ? left : 0,
          maxHeight: fixed ? left : double.infinity,
        ),
        parentUsesSize: true,
      );
    (rows.parentData! as BoxParentData).offset = Offset(0, top.size.height);
    final height = top.size.height + rows.size.height;
    size = constraints.constrain(
      Size(constraints.maxWidth, fixed ? math.min(height, _room) : height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final part in _Part.values) {
      final child = childForSlot(part)!;
      context.paintChild(
        child,
        offset + (child.parentData! as BoxParentData).offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final part in _Part.values) {
      final child = childForSlot(part)!;
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, at) => child.hitTest(result, position: at),
      );
      if (hit) return true;
    }
    return false;
  }
}

/// The rows' own scroll: a long glide, a soft bounce at both ends, a thin
/// bar only while it moves, and a soft edge under the heading that grows
/// with the first points.
class WalletActivityList extends StatefulWidget {
  const WalletActivityList({
    super.key,
    required this.count,
    required this.item,
  });

  final int count;
  final IndexedWidgetBuilder item;

  /// The soft edge under the heading.
  static const double edge = 16;

  @override
  State<WalletActivityList> createState() => _WalletActivityListState();
}

class _WalletActivityListState extends State<WalletActivityList> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Painted apart from the page: nothing above is drawn again for a move.
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        CupertinoScrollbar(
          controller: _scroll,
          child: ScrollConfiguration(
            // One bar only, on every kind of device.
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: ListView.builder(
              key: const ValueKey('wallet-activity-list'),
              controller: _scroll,
              physics: const _RowsPhysics(),
              // All its rows where the whole page scrolls as one.
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              itemCount: widget.count,
              itemBuilder: widget.item,
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: WalletActivityList.edge,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, _) {
                final gone = _scroll.hasClients ? _scroll.offset : 0.0;
                final shown = (gone / WalletActivityList.edge).clamp(0.0, 1.0);
                return DecoratedBox(
                  key: const ValueKey('wallet-activity-edge'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [.2, 1],
                      colors: [
                        Colors.white.withValues(alpha: shown),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

/// The iPhone's soft bounce. A finger pulling past the last row gets the
/// pull that every list has there ([PullEnd]) instead.
class _RowsPhysics extends BouncingScrollPhysics {
  const _RowsPhysics({super.parent});

  @override
  _RowsPhysics applyTo(ScrollPhysics? ancestor) =>
      _RowsPhysics(parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final end = position.maxScrollExtent;
    if (!PullEnd.contentDrag || value <= end || position.pixels > end) return 0;
    return value - end;
  }
}

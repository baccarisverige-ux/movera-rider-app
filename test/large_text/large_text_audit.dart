// Large text (job 2026-12-22): what a rider with a large system text size
// sees. Shared by the tests in this folder (not a test).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// One text that is not whole on the screen.
class TextFault {
  const TextFault(this.kind, this.text, this.rect);

  /// `dots`: ends with "…" or loses lines. `clipped`: a box cuts it.
  /// `split`: a word or an amount is broken over two lines. `outside`: it
  /// leaves the screen and nothing scrolls to it.
  final String kind;
  final String text;
  final Rect rect;

  @override
  String toString() =>
      '$kind "$text" at ${rect.left.round()},${rect.top.round()} '
      '${rect.width.round()}x${rect.height.round()}';
}

final _letter = RegExp(r'[\p{L}\d]', unicode: true);

/// The part of [box] that its ancestors let through, and whether something
/// that scrolls is among those that cut it.
(Rect, bool) _shown(RenderBox box, Rect rect, Rect screen) {
  var shown = rect;
  var scrolls = false;
  RenderObject child = box;
  var parent = box.parent;
  while (parent != null) {
    if (parent is RenderAbstractViewport) scrolls = true;
    final clip = parent.describeApproximatePaintClip(child);
    if (clip != null && parent is! RenderAbstractViewport) {
      final global = MatrixUtils.transformRect(
        parent.getTransformTo(null),
        clip,
      );
      shown = shown.intersect(global);
    }
    child = parent;
    parent = parent.parent;
  }
  return (shown, scrolls);
}

bool _painted(RenderObject object) {
  RenderObject? at = object;
  while (at != null) {
    if (at is RenderOpacity && at.opacity < 0.05) return false;
    if (at is RenderAnimatedOpacity && at.opacity.value < 0.05) return false;
    if (at is RenderOffstage && at.offstage) return false;
    at = at.parent;
  }
  return true;
}

/// Every text of the screen that is not whole.
List<TextFault> textFaults(WidgetTester tester) {
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final faults = <TextFault>[];
  for (final element in find.byType(RichText).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !_painted(box)) continue;
    final text = box.text.toPlainText(includePlaceholders: false).trim();
    if (!text.contains(_letter)) continue;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    if (rect.isEmpty) continue;
    final (shown, scrolls) = _shown(box, rect, screen);
    if (!scrolls && !rect.overlaps(screen)) continue;
    void add(String kind) => faults.add(TextFault(kind, text, rect));
    if (box.didExceedMaxLines ||
        box.textSize.height > box.size.height + 1 ||
        box.textSize.width > box.size.width + 1) {
      add('dots');
    } else if (shown.width < rect.width - 1.5 ||
        shown.height < rect.height - 1.5) {
      add('clipped');
    } else if (!scrolls &&
        (rect.right > screen.right + 1 ||
            rect.left < -1 ||
            rect.bottom > screen.bottom + 1)) {
      add('outside');
    }
    if (_splitsAWord(box)) add('split');
  }
  return faults;
}

bool _splitsAWord(RenderParagraph box) {
  final raw = box.text.toPlainText();
  if (box.textSize.height < 1) return false;
  double? top(int i) {
    final boxes = box.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    return boxes.isEmpty ? null : boxes.first.top;
  }

  for (var i = 1; i < raw.length; i++) {
    final (a, b) = (raw[i - 1], raw[i]);
    // Inside a word, and between the parts of an amount ("259,00 kr").
    final word = _letter.hasMatch(a) && _letter.hasMatch(b);
    final amount =
        (RegExp(r'\d').hasMatch(a) && RegExp('[.,]').hasMatch(b)) ||
        (RegExp('[.,]').hasMatch(a) && RegExp(r'\d').hasMatch(b));
    if (!word && !amount) continue;
    final (y0, y1) = (top(i - 1), top(i));
    if (y0 != null && y1 != null && (y1 - y0).abs() > 6) {
      return true;
    }
  }
  return false;
}

/// Why [finder] cannot be used as it stands, or null when it is whole and a
/// tap in its middle and near its four sides reaches it.
String? controlFault(WidgetTester tester, Finder finder) {
  final found = finder.evaluate();
  if (found.isEmpty) return 'not there';
  final box = found.first.renderObject! as RenderBox;
  final rect = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final (shown, _) = _shown(box, rect, screen);
  var seen = shown.intersect(screen);
  RenderObject? at = box.parent;
  while (at != null) {
    if (at is RenderAbstractViewport && at is RenderBox) {
      final port = at as RenderBox;
      seen = seen.intersect(
        MatrixUtils.transformRect(
          port.getTransformTo(null),
          Offset.zero & port.size,
        ),
      );
    }
    at = at.parent;
  }
  if (seen.width <= 0 || seen.height <= 0) return 'not on the screen';
  final part =
      math.max(0, seen.width) *
      math.max(0, seen.height) /
      (rect.width * rect.height);
  if (part < 0.98) return 'only ${(part * 100).round()} % on the screen';
  for (final (x, y) in [
    (0.1, .5),
    (0.5, .5),
    (0.9, .5),
    (0.5, .1),
    (0.5, .9),
  ]) {
    final point = Offset(
      rect.left + rect.width * x,
      rect.top + rect.height * y,
    );
    final hit = HitTestResult();
    tester.binding.hitTestInView(hit, point, view.viewId);
    bool inside(HitTestEntry e) {
      RenderObject? at = e.target is RenderObject
          ? e.target as RenderObject
          : null;
      while (at != null) {
        if (at == box) return true;
        at = at.parent;
      }
      return false;
    }

    if (!hit.path.any(inside)) {
      return 'covered at ${(x * 100).round()} % across, '
          '${(y * 100).round()} % down';
    }
  }
  return null;
}

/// The faults of the texts inside [finder].
List<TextFault> faultsIn(WidgetTester tester, Finder finder) {
  final inside = find
      .descendant(of: finder, matching: find.byType(RichText))
      .evaluate()
      .map((e) => (e.renderObject! as RenderParagraph).text.toPlainText())
      .map((t) => t.trim())
      .toSet();
  final area = tester.getRect(finder.first).inflate(60);
  return [
    for (final f in textFaults(tester))
      if (inside.contains(f.text) && area.overlaps(f.rect)) f,
  ];
}

/// Swipes up from several heights until [seen] is true.
Future<bool> swipeUntil(WidgetTester tester, bool Function() seen) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  // Small steps, so nothing is passed between two looks.
  for (var i = 0; i < 90; i++) {
    if (seen()) return true;
    await tester.dragFrom(
      Offset(size.width * 0.5, size.height * const [0.6, 0.8][i % 2]),
      const Offset(0, -45),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  return seen();
}

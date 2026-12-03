import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Keeps a form's main button (and what sits between it and the field)
/// in view right above the on-screen keyboard.
///
/// Owner 2026-10-30 (rider sign-in video on an iPhone): "When clic on any
/// box to fill, why the botton continue doesnt show up with keyboard!?"
/// Tapping the phone field opened the keyboard, the page scrolled only far
/// enough to show the field (Flutter's own caret scroll), and the terms
/// tick and Continue stayed under the keyboard.
///
/// Wrap the main button of a form whose fields scroll with it. Whenever
/// the keyboard covers part of the screen (`MediaQuery.viewInsets.bottom`,
/// which Flutter web fills from `window.visualViewport` on iPhone Safari
/// and Android Chrome while a field is edited, and the OS fills in the
/// store apps) and a text field of the same scroll view has focus, the
/// page jumps so this button sits just above the keyboard; the focused
/// field is then kept on screen too (it wins when both cannot fit).
///
/// A jump, not an animation: the caret scroll Flutter starts at the same
/// moment would otherwise cancel it half-way.
class KeyboardAnchor extends StatefulWidget {
  const KeyboardAnchor({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardAnchor> createState() => _KeyboardAnchorState();
}

class _KeyboardAnchorState extends State<KeyboardAnchor>
    with WidgetsBindingObserver {
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_schedule);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _schedule();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A new size reaches this subtree through MediaQuery.
    MediaQuery.sizeOf(context);
    _schedule();
  }

  /// After the next layout, when the new inset has shrunk the page.
  void _schedule() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      reveal();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @visibleForTesting
  void reveal() {
    if (!mounted) return;
    final focused = _editingField();
    if (focused == null) return;
    final mine = Scrollable.maybeOf(context);
    if (mine == null) return;
    // Only the field of this form: a field in a sheet or another page has
    // its own scroll view.
    if (!identical(Scrollable.maybeOf(focused)?.position, mine.position)) {
      return;
    }
    // Job C (owner 2026-12-02 "Yes, fix in rider too"; the driver crashed
    // with "Null check" in RenderSliverMultiBoxAdaptor.childMainAxisPosition
    // here): no error escapes it. Each step runs only when the box and
    // every lazy-list child above it, up to the root, are laid out; the
    // move awaits each scroll level's Future inside a try/catch (_show).
    // The field step runs on the NEXT frame, after the button move is laid
    // out, and checks again that the keyboard is open and a text field has
    // focus (the page may have left while the keyboard animated).
    unawaited(_show(context, ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Again: the keyboard may have closed, or focus left the text field.
      final now = _editingField();
      if (now == null) return;
      final mine = Scrollable.maybeOf(context);
      if (mine == null ||
          !identical(Scrollable.maybeOf(now)?.position, mine.position)) {
        return;
      }
      unawaited(_show(now, ScrollPositionAlignmentPolicy.keepVisibleAtStart));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// The focused text field while the keyboard is open, else null.
  BuildContext? _editingField() {
    // The view's own inset: inside a Scaffold body MediaQuery has it
    // removed already (the body is the part above the keyboard).
    if (View.of(context).viewInsets.bottom <= 0) return null;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted) return null;
    if (focused.findAncestorStateOfType<EditableTextState>() == null &&
        focused.widget is! EditableText) {
      return null;
    }
    return focused;
  }

  /// Moves every scroll view above [target], innermost first, like
  /// Scrollable.ensureVisible, but each level's Future is awaited here so
  /// an error lands in this try/catch instead of escaping as an unhandled
  /// async error (Scrollable.ensureVisible is async in Flutter 3.47 and its
  /// Future was dropped, so a try/catch around it caught nothing).
  static Future<void> _show(
    BuildContext target,
    ScrollPositionAlignmentPolicy policy,
  ) async {
    try {
      if (!target.mounted) return;
      RenderObject? object = target.findRenderObject();
      ScrollableState? scrollable = Scrollable.maybeOf(target);
      while (scrollable != null && scrollable.mounted) {
        // Checked again at every level: the move below may relayout.
        if (!_laidOut(object)) return;
        await scrollable.position.ensureVisible(
          object!,
          alignmentPolicy: policy,
        );
        if (!scrollable.mounted) return;
        object = scrollable.context.findRenderObject();
        scrollable = Scrollable.maybeOf(scrollable.context);
      }
    } catch (error) {
      // Last guard: moving the page is a comfort, never worth a crash.
      debugPrint('KeyboardAnchor: reveal skipped ($error)');
    }
  }

  /// True when [node] and every list child above it, through EVERY
  /// viewport up to the root, were laid out in the last pass (what
  /// ensureVisible reads at each level).
  static bool _laidOut(RenderObject? node) {
    if (node == null || !node.attached) return false;
    if (node is RenderBox && !node.hasSize) return false;
    for (RenderObject? at = node; at != null; at = at.parent) {
      if (!at.attached) return false;
      final data = at.parentData;
      if (data is SliverMultiBoxAdaptorParentData &&
          data.layoutOffset == null) {
        return false;
      }
      if (at is RenderSliver && at.geometry == null) return false;
      if (at is RenderBox && !at.hasSize) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

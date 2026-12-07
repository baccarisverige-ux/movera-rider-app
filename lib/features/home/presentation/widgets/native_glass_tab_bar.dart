import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';

/// Owner 2026-12-07 (PROTOTYPE): on iOS 26+ the tab bar is Apple's own
/// UITabBar (system Liquid Glass, as in WhatsApp), shown through a platform
/// view registered in ios/Runner/AppDelegate.swift ("movera/glass_tab_bar").
/// Older iOS, Android and web keep the Flutter bar ([LiquidGlassNavRow]).
///
/// The parent owns the selection, as with [LiquidGlassNavRow]: a tap on a
/// selecting entry calls its onTap and the parent changes [selectedIndex];
/// an action entry (Schedule, selects false) runs and the system bar goes
/// back to [selectedIndex].
class NativeGlassTabBar extends StatefulWidget {
  const NativeGlassTabBar({
    super.key,
    required this.entries,
    required this.selectedIndex,
    required this.fallback,
    this.onMeasured,
    this.fallbackHeight = 62,
  });

  /// Today's bar's laid-out height (its slot). While the system bar is not
  /// shown the widget is at least this tall; once shown it is exactly the
  /// view's height (Apple's bar + [margin]), so no part of the view sits
  /// outside the widget (every touch on it reaches it).
  final double fallbackHeight;

  /// Called when Apple's bar reports its real height (pt), and with null
  /// when today's bar is back. [HomeSheetScroll.reportedBarHeight] is the
  /// one source the sheet and the tab pages read.
  ///
  /// [bottomInset] is the room Apple's bar keeps under its visible capsule
  /// (the simulator shows an 83 pt bar with a 62 pt capsule at its top);
  /// the parent moves the bar down by it so the CAPSULE sits on the old
  /// bottom line. [visibleHeight] is the capsule's height.
  final void Function(double? visibleHeight, double bottomInset)? onMeasured;

  /// Clear space around Apple's bar inside the view (above and at the
  /// sides) so its bubble is not cut. Transparent; takes no touches.
  static const double margin = 12;

  final List<LiquidGlassNavEntry> entries;
  final int selectedIndex;

  /// Today's Flutter bar, laid out in the same slot. Shown instead of the
  /// system bar when the native view is not created within [createTimeout]
  /// or its channel throws (Fable point 1: never an empty space).
  final Widget fallback;

  /// How long the native view may take to appear, counted from the first
  /// build of the UiKitView (not from initState, so drawing the icons does
  /// not count). A UIKit platform view is normally created within a frame
  /// or two (well under 100 ms); 2 s is ~20x that margin for a cold start
  /// on an old phone, yet short enough that a broken view is replaced by
  /// today's bar before the rider looks for it (today's bar shows during
  /// the wait anyway, so the wait is never an empty hole).
  static const Duration createTimeout = Duration(seconds: 2);

  /// APPLEBAR step 1 (owner "adjust the position"): today's bar is laid out
  /// in a slot of 62 pt (minus 30 pt each side) and drawn at 84% from its
  /// bottom centre. A UITabBar gets no safe area inside a platform view, so
  /// Dart gives the native view exactly that drawn frame: same bottom gap,
  /// height and side gaps as today's bar.
  static const double drawnFraction = 0.84;

  /// Phone result on aec44d85: pinning Apple's bar to our 52 pt crushed
  /// its layout (labels on the icons, cut bubble). The view now only
  /// shares the old bar's BOTTOM line and side width; its height is
  /// Apple's own, starting from this guess until UIKit reports it.
  static const double firstHeight = 62;

  /// The not-yet-shown native view: invisible to the eye, but still
  /// composited (opacity 0 would skip it, and UIKit would never lay it
  /// out to measure it).
  static const double hiddenOpacity = 0.02;

  /// Outline colours as today ([PremiumBottomNavItem]): selected ink,
  /// others subtle grey. The Account icon keeps its own blue.
  static const Color selectedInk = MoveraTokens.ink;
  static const Color unselectedInk = MoveraTokens.subtle;

  static const MethodChannel _support = MethodChannel('movera/glass_tab_bar');

  static bool? _supported;

  /// Once the native view failed, the Flutter bar stays for the session
  /// (no late swap, even if the view is created after the timeout).
  static bool _failedThisSession = false;

  @visibleForTesting
  static void debugResetFailure() => _failedThisSession = false;

  /// True when the system Liquid Glass tab bar can be used (iOS 26 or
  /// later). Read once at start-up by [warmUp]; false until then.
  static bool get supported => _supported ?? false;

  /// Asks the native side once whether iOS 26+ is running.
  static Future<void> warmUp() async {
    if (_supported != null) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      _supported = false;
      return;
    }
    try {
      _supported = await _support.invokeMethod<bool>('isSupported') ?? false;
    } on Object {
      _supported = false;
    }
  }

  @visibleForTesting
  static set debugSupported(bool? v) => _supported = v;

  @override
  State<NativeGlassTabBar> createState() => _NativeGlassTabBarState();
}

class _NativeGlassTabBarState extends State<NativeGlassTabBar> {
  MethodChannel? _channel;
  Map<String, Object?>? _params;
  Timer? _timeout;
  bool _failed = NativeGlassTabBar._failedThisSession;
  bool _shown = false;

  /// Apple's own bar height, as UIKit measures it (sizeThatFits), sent by
  /// the native view ("measured"). Until then a generous first guess.
  double? _barHeight;

  /// The visible glass inside Apple's bar (from UIKit): its top and the
  /// empty room under it. Without a glass rect, the whole frame.
  double _glassTop = 0;
  double _glassUnder = 0;

  @override
  void initState() {
    super.initState();
    _buildParams().catchError((Object _) => _fail());
  }

  /// A failure counts only while this bar is on screen (an answer that
  /// arrives after Home is disposed, e.g. on log out, is not a failure).
  void _fail() {
    _timeout?.cancel();
    if (!mounted || _failed) return;
    NativeGlassTabBar._failedThisSession = true;
    widget.onMeasured?.call(null, 0);
    setState(() => _failed = true);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  /// The SVG icons as PNG (3x), so UIKit shows the same icons as today.
  Future<void> _buildParams() async {
    const px = 66; // 22 pt at 3x.
    final icons = <Uint8List>[];
    for (final e in widget.entries) {
      final info = await vg.loadPicture(SvgAssetLoader(e.iconAsset), null);
      final scale = px / info.size.longestSide;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..scale(scale);
      c.drawPicture(info.picture);
      info.picture.dispose();
      final img = await rec.endRecording().toImage(px, px);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      icons.add(png!.buffer.asUint8List());
    }
    if (!mounted) return;
    setState(() {
      _params = {
        'labels': [for (final e in widget.entries) e.label],
        'icons': icons,
        'template': [for (final e in widget.entries) e.tintIcon],
        'selected': widget.selectedIndex,
        'selectedInk': NativeGlassTabBar.selectedInk.toARGB32(),
        'unselectedInk': NativeGlassTabBar.unselectedInk.toARGB32(),
      };
    });
  }

  void _created(int id) {
    if (_failed) return; // Too late: the Flutter bar stays.
    _channel = MethodChannel('movera/glass_tab_bar_$id')
      ..setMethodCallHandler((call) async {
        if (call.method == 'measured') {
          _apply(call.arguments);
          return;
        }
        if (call.method != 'tap') return;
        final i = call.arguments as int;
        final e = widget.entries[i];
        if (!e.selects) {
          // Schedule: run it; the system bar goes back to the tab.
          unawaited(_select(widget.selectedIndex));
          if (e.canOpen?.call() ?? true) e.onTap();
          return;
        }
        e.onTap();
      });
    unawaited(_ask());
  }

  /// Asks the view for its bar size right after it is created (a push
  /// sent before Dart listened would be lost); later changes are pushed.
  Future<void> _ask() async {
    try {
      _apply(await _channel?.invokeMethod<Object?>('measure'));
    } on PlatformException {
      if (mounted && _channel != null) _fail();
    } on MissingPluginException {
      // An older native side: wait for its push or the timer.
    }
  }

  /// The bar's real frame after layout, from UIKit.
  void _apply(Object? size) {
    if (size is! Map) return;
    double? n(String k) => (size[k] as num?)?.toDouble();
    final h = n('height') ?? 0;
    // Shown only once the real size is known (until then today's bar); a
    // report after the timeout is too late.
    if (!mounted || _failed || h <= 0) return;
    _timeout?.cancel();
    final top = n('capsuleTop');
    final capH = n('capsuleHeight');
    final hasCapsule = top != null && capH != null && capH > 0;
    final visible = hasCapsule ? capH : h;
    final under = hasCapsule ? (h - top - capH).clamp(0.0, h) : 0.0;
    final glassTop = hasCapsule ? top.clamp(0.0, h) : 0.0;
    if (h != _barHeight ||
        !_shown ||
        glassTop != _glassTop ||
        under != _glassUnder) {
      setState(() {
        _barHeight = h;
        _glassTop = glassTop;
        _glassUnder = under;
        _shown = true;
      });
    }
    widget.onMeasured?.call(visible, under);
  }

  Future<void> _select(int i) async {
    try {
      await _channel?.invokeMethod<void>('select', i);
    } on PlatformException {
      if (mounted && _channel != null) _fail();
    } on MissingPluginException {
      if (mounted && _channel != null) _fail();
    }
  }

  @override
  void didUpdateWidget(NativeGlassTabBar old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) {
      unawaited(_select(widget.selectedIndex));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback;
    final p = _params;
    // While the icons are drawn and the view is created, today's bar shows
    // (never an empty hole).
    if (p == null) return widget.fallback;
    // The UiKitView is built from now on: the create timer starts here.
    _timeout ??= Timer(NativeGlassTabBar.createTimeout, _fail);
    final view = Semantics(
      container: true,
      explicitChildNodes: true,
      child: UiKitView(
        key: const ValueKey('native-glass-tab-bar'),
        viewType: 'movera/glass_tab_bar',
        creationParams: p,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _created,
        gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      ),
    );
    const m = NativeGlassTabBar.margin;
    final barH = _barHeight ?? NativeGlassTabBar.firstHeight;
    final viewH = barH + m;
    return LayoutBuilder(
      builder: (context, c) {
        // The bar: the old drawn width (same side gaps), Apple's own height
        // growing upward from the old bottom line.
        final barW = c.maxWidth * NativeGlassTabBar.drawnFraction;
        final native = Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: barW + 2 * m,
            height: viewH,
            child: _BarOnlyHit(
              key: const ValueKey('native-glass-frame'),
              margin: m,
              glassTop: _glassTop,
              glassUnder: _glassUnder,
              // Until the bar is measured it is not seen (no ghost under
              // today's half-transparent bar; kept barely composited so
              // UIKit lays it out and can measure it), takes no taps and
              // is not read out.
              child: Opacity(
                opacity: _shown ? 1 : NativeGlassTabBar.hiddenOpacity,
                child: IgnorePointer(
                  ignoring: !_shown,
                  child: ExcludeSemantics(excluding: !_shown, child: view),
                ),
              ),
            ),
          ),
        );
        // One stable tree (the view is never re-parented, so never made
        // twice): once shown, the widget is exactly the view's height.
        return SizedBox(
          height: _shown || viewH > widget.fallbackHeight
              ? viewH
              : widget.fallbackHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              native,
              if (!_shown)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: widget.fallback,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Hit-tests only the bar inside the view: the clear [margin] above and at
/// the sides lets touches through to what lies below (the sheet, the map).
class _BarOnlyHit extends SingleChildRenderObjectWidget {
  const _BarOnlyHit({
    super.key,
    required this.margin,
    required this.glassTop,
    required this.glassUnder,
    super.child,
  });

  final double margin;
  final double glassTop;
  final double glassUnder;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBarOnlyHit(margin, glassTop, glassUnder);

  @override
  void updateRenderObject(BuildContext context, _RenderBarOnlyHit r) => r
    ..margin = margin
    ..glassTop = glassTop
    ..glassUnder = glassUnder;
}

/// Takes touches only on the visible glass (not the bubble room, not the
/// empty part of Apple's frame under the glass).
class _RenderBarOnlyHit extends RenderProxyBox {
  _RenderBarOnlyHit(this.margin, this.glassTop, this.glassUnder);

  double margin;
  double glassTop;
  double glassUnder;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final bar = Rect.fromLTRB(
      margin,
      margin + glassTop,
      size.width - margin,
      size.height - glassUnder,
    );
    if (!bar.contains(position)) return false;
    return super.hitTest(result, position: position);
  }
}

/// Shows [native] once the system bar is known to be available (iOS 26+),
/// else [fallback] (today's bar). Asks the native side once.
class AdaptiveGlassTabBar extends StatefulWidget {
  const AdaptiveGlassTabBar({
    super.key,
    required this.native,
    required this.fallback,
  });

  final WidgetBuilder native;
  final Widget fallback;

  @override
  State<AdaptiveGlassTabBar> createState() => _AdaptiveGlassTabBarState();
}

class _AdaptiveGlassTabBarState extends State<AdaptiveGlassTabBar> {
  @override
  void initState() {
    super.initState();
    if (NativeGlassTabBar._supported == null) {
      NativeGlassTabBar.warmUp().then((_) {
        if (mounted && NativeGlassTabBar.supported) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      NativeGlassTabBar.supported ? widget.native(context) : widget.fallback;
}

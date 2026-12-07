import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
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
  });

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
    _timeout?.cancel();
    if (mounted) setState(() => _shown = true);
    _channel = MethodChannel('movera/glass_tab_bar_$id')
      ..setMethodCallHandler((call) async {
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
    return Stack(
      fit: StackFit.expand,
      children: [
        Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            key: const ValueKey('native-glass-frame'),
            widthFactor: NativeGlassTabBar.drawnFraction,
            heightFactor: NativeGlassTabBar.drawnFraction,
            // Until the view exists only today's bar takes taps and is read
            // out (no double bar for VoiceOver).
            child: IgnorePointer(
              ignoring: !_shown,
              child: ExcludeSemantics(excluding: !_shown, child: view),
            ),
          ),
        ),
        if (!_shown) widget.fallback,
      ],
    );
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

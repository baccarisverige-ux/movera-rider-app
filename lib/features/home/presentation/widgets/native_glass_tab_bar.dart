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
  });

  final List<LiquidGlassNavEntry> entries;
  final int selectedIndex;

  /// Outline colours as today ([PremiumBottomNavItem]): selected ink,
  /// others subtle grey. The Account icon keeps its own blue.
  /// Owner-approved C5 v2 (2026-12-07): blue only on the tab under the
  /// bubble (selected = systemBlue #007AFF); every other tab, Account
  /// included, in today's grey. So every icon goes as a template icon.
  static const Color selectedInk = Color(0xFF007AFF);
  static const Color unselectedInk = MoveraTokens.subtle;

  static const MethodChannel _support = MethodChannel('movera/glass_tab_bar');

  static bool? _supported;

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

  @override
  void initState() {
    super.initState();
    unawaited(_buildParams());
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
        // C5 v2: all template (Account too), tinted by UIKit.
        'template': [for (final _ in widget.entries) true],
        'selected': widget.selectedIndex,
        'selectedInk': NativeGlassTabBar.selectedInk.toARGB32(),
        'unselectedInk': NativeGlassTabBar.unselectedInk.toARGB32(),
      };
    });
  }

  void _created(int id) {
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
    } on Object {
      // The view is gone; nothing to update.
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
    final p = _params;
    if (p == null) return const SizedBox.expand();
    return Semantics(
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

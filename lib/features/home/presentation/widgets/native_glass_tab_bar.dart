import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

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
    this.nativeIcons,
  });

  /// C5 v2 (owner 2026-12-07): the checked-in pictures in assets/applebar/
  /// (1x, 2.0x, 3.0x), one name per entry: `<name>.png` is the normal
  /// outline (a template, UIKit tints it today's grey) and
  /// `<name>_selected.png` the selected picture (blue fill and dark lines,
  /// several colours, so baked: locked to light). Null: the entries' SVGs
  /// drawn at 3x as before, no selected picture.
  final List<String>? nativeIcons;

  /// Today's Flutter bar, in the same slot. Shown while the system bar is
  /// being made, and instead of it for the rest of the session when the
  /// view is not created within [createTimeout] or its channel fails
  /// (Fable point 1: never an empty space).
  final Widget fallback;

  /// From the first UiKitView build. A UIKit platform view is normally made
  /// within a frame or two; 2 s leaves a wide margin for a cold start on an
  /// old phone, and today's bar shows meanwhile, so the wait is never a hole.
  ///
  /// Fable A (run 48001833150): it starts only after the frame that first
  /// puts the view on screen, and it is soft: when it fires, today's bar
  /// keeps showing, the hidden view stays and a late first measure (a slow
  /// cold start) still brings the system bar in. Only a channel error, or
  /// no measure at all within [hardTimeout], drops the bar for the session.
  static const Duration createTimeout = Duration(seconds: 2);

  /// No first measure at all by then: today's bar for the session.
  static const Duration hardTimeout = Duration(seconds: 20);

  /// The not-yet-ready view: invisible to the eye but still composited
  /// (opacity 0 would skip it and UIKit would never lay it out).
  static const double hiddenOpacity = 0.02;

  /// UIKit's UITabBar height on iOS 26, measured on the simulator (barH 83
  /// on 402x874 and 375x667). The bar is pinned to the bottom of its view;
  /// the slot grows upward to at least this so the whole glass takes its
  /// own touches (APPLEBAR 1.2).
  static const double uiTabBarHeight = 83;

  /// Fable fix 5: the measured glass rect in window (= Flutter screen)
  /// coordinates; null without a measure or without a found glass.
  static final ValueNotifier<Rect?> glassRect = ValueNotifier<Rect?>(null);

  /// Apple's bar is the one on screen now. False while it is made (again,
  /// after the app was in the background: [glassRect] then stays for the
  /// touch hole) and today's bar covers the slot.
  static final ValueNotifier<bool> glassShown = ValueNotifier<bool>(false);

  /// Fable fix 4: the bar frame height the view reported ("barH"); null
  /// before the first measure.
  static final ValueNotifier<double?> measuredBarHeight =
      ValueNotifier<double?>(null);

  /// The slot's bar height: [uiTabBarHeight] only before the first
  /// measure, then the reported frame height.
  static double get barFrameHeight => measuredBarHeight.value ?? uiTabBarHeight;

  /// Owner 2027-01-02 ("Build all screens and animations", the film with the
  /// sliding bubble): the drawn bar on every phone, iOS 26 too. Apple's bar
  /// stays here, unused; true brings it back.
  ///
  /// Switch hook: false gives today's bar everywhere. The owner answered
  /// "Add switch": the admin remote switch (contract #242, server, admin) is
  /// in review; the rider part (step 4) sets this from the zone document.
  static bool enabled = false;

  /// Once the system bar failed (a channel error or [hardTimeout]), today's
  /// bar stays for the session.
  static bool _failedThisSession = false;

  /// True while the system bar can be used: iOS 26+, switched on, and it
  /// has not failed this session.
  static bool get inUse =>
      supported && enabled && !forceFallback && !_failedThisSession;

  /// LENS-BAR test build only: `--dart-define=MOVERA_FORCE_FALLBACK_TABBAR=true`
  /// shows the Flutter bar on iOS 26 too (default false: the system bar).
  static const bool forceFallbackDefine = bool.fromEnvironment(
    'MOVERA_FORCE_FALLBACK_TABBAR',
  );

  /// [forceFallbackDefine], overridable in tests.
  static bool get forceFallback => _forceFallback ?? forceFallbackDefine;
  static bool? _forceFallback;

  @visibleForTesting
  static set debugForceFallback(bool? v) => _forceFallback = v;

  /// Whether the system bar failed this session (today's bar stays).
  static bool get failedThisSession => _failedThisSession;

  /// Tests: the system bar failed (channel error or no view).
  @visibleForTesting
  static void debugMarkFailed() => _failedThisSession = true;

  @visibleForTesting
  static void debugResetFailure() {
    _failedThisSession = false;
    barTop.value = null;
    measuredBarHeight.value = null;
    glassRect.value = null;
    glassShown.value = false;
  }

  /// APPLEBAR 1.1, the one bar top: the system bar's visible (glass) top,
  /// in logical px measured up from the screen bottom, from the native
  /// "measure" (window coordinates). Null while today's Flutter bar is the
  /// one shown (not iOS 26, not ready yet, switched off or failed); then
  /// [HomeSheetScroll.barTopFromBottom] uses today's bar's own top. The
  /// sheet, the tab pages and the white box listen to it.
  static final ValueNotifier<double?> barTop = ValueNotifier<double?>(null);

  /// The glass rect of one native measure, when the glass was found.
  @visibleForTesting
  static Rect? glassRectFrom(Object? m) {
    if (m is! Map || m['glassFound'] != 1.0) return null;
    double? v(String k) => (m[k] as num?)?.toDouble();
    final x = v('glassX'), y = v('glassY'), w = v('glassW'), h = v('glassH');
    if (x == null || y == null || w == null || h == null || w <= 0) {
      return null;
    }
    return Rect.fromLTWH(x, y, w, h);
  }

  /// Reads one native measure (window coordinates) into [barTop]'s value.
  @visibleForTesting
  static double? barTopFrom(Object? m) {
    if (m is! Map) return null;
    final h = (m['windowHeight'] as num?)?.toDouble();
    final y = (m['glassY'] as num?)?.toDouble();
    if (h == null || y == null || h <= 0 || y >= h) return null;
    return h - y;
  }

  final List<LiquidGlassNavEntry> entries;
  final int selectedIndex;

  /// Outline colours as today ([PremiumBottomNavItem]): selected ink,
  /// others subtle grey. The Account icon keeps its own blue.
  /// Owner-approved C5 v2 (2026-12-07): blue only on the tab under the
  /// bubble (selected = systemBlue #007AFF); every other tab, Account
  /// included, in today's grey. So every icon goes as a template icon.
  static const Color selectedInk = Color(0xFF007AFF);
  static const Color unselectedInk = MoveraTokens.subtle;

  /// TAB-BAR-ICONS (owner approved 2026-12-10, v8): the selected tab's
  /// blue and the other tabs' black, on both bars. Used when the entries
  /// carry coloured selected icons ([LiquidGlassNavEntry.selectedIconInColor]).
  static const Color tabBlue = Color(0xFF0A84FF);
  static const Color tabBlack = Color(0xFF000000);

  /// One icon's side in the pictures UIKit gets, at 3x.
  static const int iconPixels = 71;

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

  /// One SVG drawn square at [px] pixels, as a PNG (what UIKit gets).
  @visibleForTesting
  static Future<Uint8List> debugDrawSvg(String asset, int px) async {
    final info = await vg.loadPicture(SvgAssetLoader(asset), null);
    final scale = px / info.size.longestSide;
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..scale(scale)
      ..drawPicture(info.picture);
    info.picture.dispose();
    final img = await rec.endRecording().toImage(px, px);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return png!.buffer.asUint8List();
  }

  @override
  State<NativeGlassTabBar> createState() => _NativeGlassTabBarState();
}

class _NativeGlassTabBarState extends State<NativeGlassTabBar>
    with WidgetsBindingObserver {
  MethodChannel? _channel;
  Map<String, Object?>? _params;
  Timer? _timeout;
  Timer? _hardTimeout;
  bool _timerArmed = false;
  bool _failed = NativeGlassTabBar._failedThisSession;
  bool _ready = false;

  /// FOLLOWING-A-PLAN point 14 (B17): Apple's bar was seen drawn wrong (the
  /// chosen tab empty, the others blue and doubled) after long use; a
  /// restart repaired it. When the rider comes back to the app after it was
  /// in the background, the bar is made again: a new view (new key), today's
  /// bar covering the slot until it is measured, the same look. Only
  /// inactive (Control Center, a call banner) does not count.
  int _generation = 0;
  bool _wentAway = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _wentAway = true;
      case AppLifecycleState.resumed:
        if (_wentAway) {
          _wentAway = false;
          _rebuildView();
        }
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  void _rebuildView() {
    if (!mounted || _failed || _params == null) return;
    AppLog.info('glass_tab_bar.rebuild_on_resume');
    _timeout?.cancel();
    _hardTimeout?.cancel();
    _channel?.setMethodCallHandler(null);
    _channel = null;
    NativeGlassTabBar.glassShown.value = false;
    setState(() {
      _generation++;
      _ready = false;
      _timerArmed = false;
      // The tab chosen now (the old view's may be stale).
      _params = {..._params!, 'selected': widget.selectedIndex};
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _buildParams().catchError((Object _) => _fail());
  }

  /// A failure counts only while this bar is on screen with its view (an
  /// answer arriving after Home is disposed, e.g. log out, does not count).
  void _fail() {
    _timeout?.cancel();
    _hardTimeout?.cancel();
    if (!mounted || _failed) return;
    NativeGlassTabBar._failedThisSession = true;
    NativeGlassTabBar.barTop.value = null;
    NativeGlassTabBar.measuredBarHeight.value = null;
    NativeGlassTabBar.glassRect.value = null;
    NativeGlassTabBar.glassShown.value = false;
    setState(() => _failed = true);
  }

  /// The view answered its first measure: show it (the timer stops) and
  /// tell the sheet where its top is.
  void _measured(Object? m) {
    if (!mounted || _failed) return;
    final top = NativeGlassTabBar.barTopFrom(m);
    if (top == null) return;
    NativeGlassTabBar.glassRect.value = NativeGlassTabBar.glassRectFrom(m);
    NativeGlassTabBar.barTop.value = top;
    final h = m is Map ? (m['barH'] as num?)?.toDouble() : null;
    if (h != null && h > 0) NativeGlassTabBar.measuredBarHeight.value = h;
    if (_ready) return;
    final late = !(_timeout?.isActive ?? true);
    _timeout?.cancel();
    _hardTimeout?.cancel();
    AppLog.info(
      'glass_tab_bar.measured',
      extra: {
        'barTop': top.toStringAsFixed(2),
        'afterSoftTimeout': late,
        'glassFound': m is Map && m['glassFound'] == 1.0,
      },
    );
    NativeGlassTabBar.glassShown.value = true;
    setState(() => _ready = true);
  }

  /// No measure yet: today's bar keeps showing; the view stays, hidden.
  void _softTimeout() {
    if (!mounted || _ready || _failed) return;
    AppLog.info(
      'glass_tab_bar.create_timeout',
      extra: {'channel': _channel != null},
    );
    // Ask once more (the view may have been made but missed its push).
    if (_channel != null) unawaited(_askMeasure());
  }

  Future<void> _askMeasure() async {
    try {
      _measured(await _channel?.invokeMethod<Object?>('measure'));
    } on PlatformException {
      if (mounted && _channel != null) _fail();
    } on MissingPluginException {
      if (mounted && _channel != null) _fail();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    _hardTimeout?.cancel();
    _channel?.setMethodCallHandler(null);
    _channel = null;
    if (_ready) {
      NativeGlassTabBar.barTop.value = null;
      NativeGlassTabBar.measuredBarHeight.value = null;
      NativeGlassTabBar.glassRect.value = null;
      NativeGlassTabBar.glassShown.value = false;
    }
    super.dispose();
  }

  /// The pictures sent to UIKit. Home sends no [nativeIcons] (owner
  /// 2026-12-08, icons v2): each entry's SVG outline drawn at 3x, plus its
  /// one-colour selected picture ([LiquidGlassNavEntry.selectedIconAsset])
  /// when it has one. The C5 v2 asset path ([nativeIcons]) is kept unused
  /// (Rule 21).
  Future<void> _buildParams() async {
    final names = widget.nativeIcons;
    if (names != null) {
      final views = ui.PlatformDispatcher.instance.views;
      final ratio = views.isEmpty ? 3.0 : views.first.devicePixelRatio;
      final (dir, scale) = ratio >= 2.5
          ? ('3.0x/', 3.0)
          : ratio >= 1.5
          ? ('2.0x/', 2.0)
          : ('', 1.0);
      Future<Uint8List> load(String n) async => (await rootBundle.load(
        'assets/applebar/$dir$n.png',
      )).buffer.asUint8List();
      final normal = [for (final n in names) await load(n)];
      final selected = [for (final n in names) await load('${n}_selected')];
      if (!mounted) return;
      setState(
        () => _params = _paramsFor(normal, selected: selected, scale: scale),
      );
      return;
    }
    // 22 pt at 3x, 7 % bigger (owner 2026-12-26).
    const px = NativeGlassTabBar.iconPixels;
    final icons = <Uint8List>[
      for (final e in widget.entries)
        await NativeGlassTabBar.debugDrawSvg(e.iconAsset, px),
    ];
    // Icons v2: a selected picture per tab that has one (an empty entry:
    // UIKit uses the normal picture, Account as on 4be92469).
    final hasSelected = widget.entries.any((e) => e.selectedIconAsset != null);
    final selected = hasSelected
        ? <Uint8List>[
            for (final e in widget.entries)
              e.selectedIconAsset == null
                  ? Uint8List(0)
                  : await NativeGlassTabBar.debugDrawSvg(
                      e.selectedIconAsset!,
                      px,
                    ),
          ]
        : null;
    if (!mounted) return;
    setState(
      () => _params = _paramsFor(
        icons,
        selected: selected,
        // TAB-BAR-ICONS: a coloured selected icon is baked (blue fill,
        // white details); a one-colour one stays a template.
        selectedTemplate: selected == null
            ? null
            : [
                for (final e in widget.entries)
                  e.selectedIconAsset != null && !e.selectedIconInColor,
              ],
        scale: 3,
      ),
    );
  }

  bool get _coloured =>
      widget.nativeIcons == null &&
      widget.entries.any((e) => e.selectedIconInColor);

  Map<String, Object?> _paramsFor(
    List<Uint8List> icons, {
    List<Uint8List>? selected,
    List<bool>? selectedTemplate,
    required double scale,
  }) => {
    'labels': [for (final e in widget.entries) e.label],
    'icons': icons,
    // Owner 2026-12-08 (approved mockup): the C5 v2 assets ([nativeIcons])
    // are all templates; otherwise as on 4be92469, per entry: today's
    // outlines are templates (systemBlue under the bubble, grey elsewhere),
    // Account keeps its own blue picture (tintIcon false).
    'template': [
      for (final e in widget.entries) widget.nativeIcons != null || e.tintIcon,
    ],
    if (selected != null) 'selectedIcons': selected,
    // C5 v2 selected pictures are several colours: baked (locked to
    // light). Icons v2 pictures are one colour: templates, systemBlue.
    if (selected != null)
      'selectedTemplate':
          selectedTemplate ?? [for (final _ in widget.entries) false],
    'iconScale': scale,
    'selected': widget.selectedIndex,
    // Blue only on the tab under the bubble: UIKit's own systemBlue for
    // the selected title (tintColor); #007AFF is that blue in light mode.
    // TAB-BAR-ICONS: with coloured selected icons the label is the same
    // #0A84FF and the other tabs black.
    'selectedInkSystemBlue': !_coloured,
    'selectedInk':
        (_coloured ? NativeGlassTabBar.tabBlue : NativeGlassTabBar.selectedInk)
            .toARGB32(),
    'unselectedInk':
        (_coloured
                ? NativeGlassTabBar.tabBlack
                : NativeGlassTabBar.unselectedInk)
            .toARGB32(),
  };

  void _created(int id) {
    if (_failed) return; // Failed for the session: today's bar stays.
    _channel = MethodChannel('movera/glass_tab_bar_$id')
      ..setMethodCallHandler((call) async {
        if (call.method == 'measured') return _measured(call.arguments);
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
    // Ready once the first measure is in (an answer now, or the view's own
    // push after its first layout); none within createTimeout = a failure.
    unawaited(_askMeasure());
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
    // A new language: the labels and the pictures are sent again; the view
    // itself stays.
    final labels = [for (final e in widget.entries) e.label];
    final sent = _params?['labels'] as List<Object?>?;
    if (sent != null && !listEquals(sent, labels)) {
      unawaited(_resendItems());
    }
  }

  Future<void> _resendItems() async {
    try {
      await _buildParams();
      final p = _params;
      if (p == null || _channel == null) return;
      await _channel?.invokeMethod<void>('items', p);
    } on PlatformException {
      if (mounted && _channel != null) _fail();
    } on MissingPluginException {
      if (mounted && _channel != null) _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _today();
    final p = _params;
    // While the icons are drawn, today's bar (never an empty hole).
    if (p == null) return _today();
    // The timers start after the frame that first puts the view on screen
    // (Fable A: not during a cold start's first build).
    if (!_timerArmed) {
      _timerArmed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _ready || _failed) return;
        _timeout = Timer(NativeGlassTabBar.createTimeout, _softTimeout);
        _hardTimeout = Timer(NativeGlassTabBar.hardTimeout, () {
          AppLog.info('glass_tab_bar.hard_timeout');
          _fail();
        });
      });
    }
    final view = Semantics(
      container: true,
      explicitChildNodes: true,
      child: UiKitView(
        key: _generation == 0
            ? const ValueKey('native-glass-tab-bar')
            : ValueKey('native-glass-tab-bar-$_generation'),
        viewType: 'movera/glass_tab_bar',
        creationParams: p,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _created,
        gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      ),
    );
    // One stable tree (the view is never re-parented). Once ready the view
    // fills the slot exactly as on 4be92469; until then it is not seen,
    // takes no taps and is not read out, and today's bar shows on top.
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: _ready ? 1 : NativeGlassTabBar.hiddenOpacity,
          child: IgnorePointer(
            ignoring: !_ready,
            child: ExcludeSemantics(excluding: !_ready, child: view),
          ),
        ),
        if (!_ready) _today(),
      ],
    );
  }

  Widget _today() =>
      Align(alignment: Alignment.bottomCenter, child: widget.fallback);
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
      // The constant first: the system bar stays out of the web's main file.
      !kIsWeb &&
          NativeGlassTabBar.supported &&
          NativeGlassTabBar.enabled &&
          !NativeGlassTabBar.forceFallback &&
          !NativeGlassTabBar._failedThisSession
      ? widget.native(context)
      : widget.fallback;
}

/// The white ground of Apple's bar with the clean edge (owner 2026-12-27,
/// APPROVED-home-2): behind the glass, where the iPhone says that the
/// glass stands, and only while Apple's bar is the one on screen (else
/// today's bar shows, with its own ground).
class GlassBarGround extends StatelessWidget {
  const GlassBarGround({super.key, required this.origin, required this.child});

  /// The window place of [child]'s top left corner; the glass is measured in
  /// the window.
  final Offset origin;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      ListenableBuilder(
        listenable: Listenable.merge([
          NativeGlassTabBar.glassRect,
          NativeGlassTabBar.glassShown,
        ]),
        builder: (context, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            if (NativeGlassTabBar.glassShown.value)
              if (NativeGlassTabBar.glassRect.value case final glass?)
                Positioned.fromRect(
                  rect: glass.shift(-origin),
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      key: ValueKey('glass-bar-ground'),
                      decoration: BoxDecoration(
                        color: Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                        border: Border.fromBorderSide(
                          BorderSide(
                            color: RiderLook.barLine,
                            width: RiderLook.barLineWidth,
                          ),
                        ),
                        boxShadow: RiderLook.barShadow,
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
      child,
    ],
  );
}

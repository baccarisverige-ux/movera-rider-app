import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/maps/sheet_map_rule.dart';

/// Point 18 (owner 2026-12-22: the Google logo "must move with the sheet
/// like smoothly, like it's one part"; 2026-12-23: on every map screen): a
/// map under a sheet.
///
/// [covered] says how many points of the map box's lower edge are covered
/// now, [sheet] tells when that changes. The map gets that as its live
/// padding ([CustomGoogleMap.livePadding]): the map widget is not built
/// again in a slide, only the padding goes out. What has no controller of
/// its own (a card, a panel, a sheet that slides away) is wrapped in a
/// [MapCover] and counts through [covers].
///
/// Phones: the padding is the same at top and bottom, so the map's picture
/// never moves by it. A sheet over more than about half the box: the box
/// goes up with the sheet ([SheetMapRule]). The web has no padding; there
/// Google's own logo and legal text are moved in the page (see
/// web/rider_map_camera.js), at any height, and the box never moves.
class LogoOverSheet extends StatefulWidget {
  const LogoOverSheet({
    super.key,
    required this.height,
    required this.builder,
    this.sheet,
    this.covered,
    this.covers,
    this.fixedLift,
    this.beside = 0,
  });

  /// The map box's height.
  final double height;
  final Listenable? sheet;
  final double Function()? covered;
  final MapCovers? covers;

  /// A still pin reads the ground under it, so the box may not move with the
  /// sheet: it stands this far up all the time. Null: [SheetMapRule].
  final double? fixedLift;

  /// Room at the left of the logo for this screen (something stands there, or
  /// its picture asks for it), on top of the map's own small margin. The
  /// right side gets the same, so the map's centre stays.
  final double beside;
  final Widget Function(
    BuildContext context,
    ValueListenable<EdgeInsets> padding,
  )
  builder;

  /// The web's way. Tests may set it.
  static bool web = kIsWeb;

  /// The switch: a build with `--dart-define=MOVERA_LOGO_ON_SHEET=false`
  /// leaves Google's logo where the map draws it, on phones and the web.
  static bool enabled = const bool.fromEnvironment(
    'MOVERA_LOGO_ON_SHEET',
    defaultValue: true,
  );

  /// Google's free space around its logo: 5 under it, 10 over and beside it.
  static const double around = 10;

  static bool get _iPhone =>
      !web && defaultTargetPlatform == TargetPlatform.iOS;

  // The logo as the map itself draws it. iPhone: measured on the owner's
  // phone (build 158). Web: measured in the page. Android: not measured, it
  // is counted with the larger of the two.

  /// What this part adds under the logo; the iPhone's map keeps [ownUnder].
  static double get under => _iPhone ? 0 : 5;
  static double get ownUnder => _iPhone ? 6 : 0;

  /// Where the logo starts at [beside] 0. The web page counts from the map's
  /// edge (never less than [around]).
  static double get ownLeft => web ? 0 : 5;
  static double get logoWidth => _iPhone ? 58.3 : 66;
  static double get logoHeight => _iPhone ? 21.3 : 26;

  /// The logo's middle over the sheet's top edge.
  static double get logoMiddle => under + ownUnder + logoHeight / 2;

  /// More room under a round button on the right that stands on the sheet:
  /// in the browser Google's legal text is there.
  static double get legalRoom => web && enabled ? 10 : 0;

  /// How far the box stands up for [covered] points in a box [height] high.
  /// A camera fit takes this off the bottom and adds it to the top: then
  /// the route stands on the screen where it stood without it.
  static double lift(double covered, double height) => web || !enabled
      ? 0
      : SheetMapRule.lift(math.max(0, covered) + under, room: height);

  /// Phones, a map that may not move ([fixedLift]): how far its box must
  /// run on above the screen so that the logo can stand on a sheet of
  /// [highest] in a screen of [height]. The web needs none.
  static double roomAbove(double height, double highest) => web || !enabled
      ? 0
      : math.max(0.0, 2 * (highest + under) + SheetMapRule.minRoom - height);

  /// The map's padding for the same.
  static EdgeInsets padding(
    double covered,
    double height, {
    double? fixedLift,
  }) {
    if (!enabled) return EdgeInsets.zero;
    final cover = math.max(0.0, covered) + under;
    if (web) return EdgeInsets.only(bottom: math.min(cover, height));
    final up = fixedLift ?? lift(covered, height);
    final most = math.max(0.0, (height - SheetMapRule.minRoom) / 2);
    return EdgeInsets.symmetric(vertical: (cover - up).clamp(0.0, most));
  }

  @override
  State<LogoOverSheet> createState() => _LogoOverSheetState();
}

class _LogoOverSheetState extends State<LogoOverSheet> {
  final ValueNotifier<EdgeInsets> _padding = ValueNotifier(EdgeInsets.zero);
  double _lift = 0;
  double _pixelRatio = 1;
  Widget? _map;

  @override
  void initState() {
    super.initState();
    widget.sheet?.addListener(_moved);
    widget.covers?.addListener(_moved);
    widget.covers?._map = _box;
  }

  RenderBox? _box() =>
      mounted ? context.findRenderObject() as RenderBox? : null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    _read();
  }

  @override
  void didUpdateWidget(LogoOverSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _map = null;
    if (oldWidget.sheet != widget.sheet) {
      oldWidget.sheet?.removeListener(_moved);
      widget.sheet?.addListener(_moved);
    }
    if (oldWidget.covers != widget.covers) {
      oldWidget.covers?.removeListener(_moved);
      widget.covers?.addListener(_moved);
    }
    widget.covers?._map = _box;
    _read();
  }

  /// Reads the sheet's place; whole screen pixels, so no message goes to the
  /// map for a change nobody can see. True: the box itself moved.
  bool _read() {
    final covered = math.max(
      widget.covered?.call() ?? 0,
      widget.covers?.covered ?? 0,
    );
    final pad = LogoOverSheet.padding(
      covered,
      widget.height,
      fixedLift: widget.fixedLift,
    );
    double whole(double v) => (v * _pixelRatio).roundToDouble() / _pixelRatio;
    final beside = LogoOverSheet.enabled ? widget.beside : 0.0;
    _padding.value = EdgeInsets.fromLTRB(
      beside,
      whole(pad.top),
      beside,
      whole(pad.bottom),
    );
    final lift = LogoOverSheet.web || !LogoOverSheet.enabled
        ? 0.0
        : widget.fixedLift ?? LogoOverSheet.lift(covered, widget.height);
    if (lift == _lift) return false;
    _lift = lift;
    return true;
  }

  void _moved() {
    if (!mounted || !_read()) return;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    // Told in the middle of a build or layout: the box follows after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.sheet?.removeListener(_moved);
    widget.covers?.removeListener(_moved);
    _padding.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, -_lift),
    child: _map ??= widget.builder(context, _padding),
  );
}

/// How much of a map's lower edge its [MapCover]s cover, as they stand on
/// the screen (slides and other moves counted). One per map screen.
class MapCovers extends ChangeNotifier {
  RenderBox? Function()? _map;
  final Map<Object, double> _covered = <Object, double>{};
  bool _disposed = false;

  /// Whether anything stands there (also when it is below the screen).
  bool get any => _covered.isNotEmpty;

  double get covered => _covered.values.fold(0, math.max);

  void _set(Object cover, double? value) {
    if (_disposed) return;
    final before = (any, covered);
    if (value == null) {
      _covered.remove(cover);
    } else {
      _covered[cover] = value;
    }
    if ((any, covered) != before) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Something that stands over the map's lower edge. Its place is read at the
/// end of every frame that is drawn (it asks for no frame itself), so the
/// logo gets its new place in the same frame.
class MapCover extends SingleChildRenderObjectWidget {
  const MapCover({
    super.key,
    required this.covers,
    this.active = true,
    required super.child,
  });

  final MapCovers covers;

  /// False: it does not count now (its sheet's controller tells the place).
  final bool active;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMapCover(covers, active);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderMapCover)
    ..covers = covers
    ..active = active;
}

class _RenderMapCover extends RenderProxyBox {
  _RenderMapCover(this._covers, this.active);

  bool active;

  MapCovers _covers;
  set covers(MapCovers value) {
    if (identical(value, _covers)) return;
    _covers._set(this, null);
    _covers = value;
  }

  bool _watching = false;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_watching) return;
    _watching = true;
    SchedulerBinding.instance.addPostFrameCallback(_read);
  }

  void _read(Duration _) {
    if (!attached) {
      _watching = false;
      _covers._set(this, null);
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback(_read);
    if (!active) {
      _covers._set(this, null);
      return;
    }
    final map = _covers._map?.call();
    if (!hasSize || map == null || !map.attached || !map.hasSize) return;
    final top = map.globalToLocal(localToGlobal(Offset.zero)).dy;
    if (!top.isFinite) return;
    _covers._set(this, (map.size.height - top).clamp(0.0, map.size.height));
  }
}

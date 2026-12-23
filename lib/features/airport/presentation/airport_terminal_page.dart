import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_parts.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart'
    show PickupPin, pickupPinDrop, pickupPinLift, pickupPinTipOffset;
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';

/// What the map under the airport screen reports (the real map or a test
/// stand-in): camera moves, and a way to move the camera.
typedef AirportMapBuilder =
    Widget Function(
      BuildContext context,
      CameraPosition initial,
      AirportMapCallbacks callbacks,
    );

class AirportMapCallbacks {
  const AirportMapCallbacks({
    required this.onCreated,
    required this.onMoveStarted,
    required this.onMove,
    required this.onIdle,
  });
  final void Function(GoogleMapController controller) onCreated;
  final VoidCallback onMoveStarted;
  final void Function(CameraPosition position) onMove;
  final VoidCallback onIdle;
}

/// AIRPORT-TERMINAL (owner 2026-12-14, contract v0.18.224): map on top, a
/// draggable sheet (opens at the mockup height, lifts up to leave the top
/// 15 % of map, pulls down), Terminal | Airline (Terminal default). The pin
/// is the Set pickup pin, black, with the same lift and drop; it snaps only
/// to the airport's allowed points, the wheel follows it, and a wheel or
/// airline pick moves the pin and camera to that point. Pops the chosen
/// [AirportPoint] (null on back).
class AirportTerminalPage extends StatefulWidget {
  const AirportTerminalPage({
    super.key,
    required this.airport,
    this.initialPointId,
    this.mapBuilder,
    this.onUseCurrentLocation,
    this.onConfirm,
  });

  final AirportPickup airport;
  final String? initialPointId;

  /// Owner 2026-12-15 (airport PICKUP on Set pickup): the terminal is
  /// optional. When set, "Use current location" under Confirm closes this
  /// screen and runs it (Set pickup's My location); the back arrow keeps
  /// the pin. Null (a destination): no such button.
  final VoidCallback? onUseCurrentLocation;

  /// Fable item 5 (a destination): when set, Confirm hands the point here
  /// and this screen stays, busy, until the next screen covers it (the
  /// caller removes it then); null: Confirm closes it with the point.
  final ValueChanged<AirportPoint>? onConfirm;

  /// Null = the real Google map.
  final AirportMapBuilder? mapBuilder;

  /// The sheet's opening, lowest and highest share of the screen height.
  static const openShare = 0.5;
  static const minShare = 0.36;
  static const maxShare = 0.85;
  static const zoom = 15.0;

  @override
  State<AirportTerminalPage> createState() => AirportTerminalPageState();
}

class AirportTerminalPageState extends State<AirportTerminalPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lift = pickupPinLift(this);
  late final CurvedAnimation _pinDrop = pickupPinDrop(_lift);
  late int _selected;
  late final FixedExtentScrollController _wheel;
  final _search = TextEditingController();
  bool _airline = false;
  double _share = AirportTerminalPage.openShare;
  GoogleMapController? _map;
  late LatLng _target;
  double _zoom = AirportTerminalPage.zoom;
  bool _moving = false;
  bool _wheelFromMap = false;
  Size _size = Size.zero;
  bool _fitted = false;

  /// The zoom that shows every allowed point in the map above the sheet
  /// (13 to 17).
  double _fitZoom() {
    final lats = [for (final p in _points) p.at.latitude];
    final lngs = [for (final p in _points) p.at.longitude];
    final cosLat = math.cos(selected.at.latitude * math.pi / 180);
    final spanY = (lats.reduce(math.max) - lats.reduce(math.min)) * 111320;
    final spanX =
        (lngs.reduce(math.max) - lngs.reduce(math.min)) * 111320 * cosLat;
    // The selected point sits at the pin, so each side needs the full span.
    final mpp = math.max(
      spanX / (_size.width / 2 - 40),
      spanY / (_sheetTop / 2 - 40),
    );
    if (mpp <= 0) return AirportTerminalPage.zoom;
    final z = math.log(156543.03392 * cosLat / mpp) / math.ln2;
    return z.clamp(13.0, 17.0);
  }

  List<AirportPoint> get _points => widget.airport.points;
  AirportPoint get selected => _points[_selected];
  bool get airlineMode => _airline;
  double get sheetShare => _share;

  @override
  void initState() {
    super.initState();
    final i = _points.indexWhere((p) => p.pointId == widget.initialPointId);
    _selected = i < 0 ? 0 : i;
    _wheel = FixedExtentScrollController(initialItem: _selected);
    _target = LatLng(selected.at.latitude, selected.at.longitude);
  }

  @override
  void dispose() {
    _pinDrop.dispose();
    _lift.dispose();
    _wheel.dispose();
    _search.dispose();
    super.dispose();
  }

  // ---- geometry: flat-map maths around the camera target ----

  double get _mpp =>
      156543.03392 *
      math.cos(_target.latitude * math.pi / 180) /
      math.pow(2, _zoom);

  double get _sheetTop => _size.height * (1 - _share);

  /// The pin's tip: the middle of the map left above the sheet.
  /// The middle of the map box on the screen: it stands up over a high
  /// sheet, with the Google logo ([LogoOverSheet]).
  double get _mapCentreY =>
      _size.height / 2 -
      LogoOverSheet.lift(_size.height * _share, _size.height);

  double get _pinTipY => _sheetTop / 2 + 20;

  /// Screen pixels of [at] with the camera at [_target] (map fills screen).
  Offset _screenOf(GeoPoint at) {
    final mpp = _mpp;
    final dx =
        (at.longitude - _target.longitude) *
        111320 *
        math.cos(_target.latitude * math.pi / 180) /
        mpp;
    final dy = -(at.latitude - _target.latitude) * 111320 / mpp;
    return Offset(_size.width / 2 + dx, _mapCentreY + dy);
  }

  /// Tests: the camera the page works with.
  @visibleForTesting
  CameraPosition get cameraForTest =>
      CameraPosition(target: _target, zoom: _zoom);

  /// The ground point under the pin's tip.
  GeoPoint get pinGround {
    final dy = _pinTipY - _mapCentreY;
    return GeoPoint(_target.latitude - dy * _mpp / 111320, _target.longitude);
  }

  /// The camera target that puts [at] under the pin's tip.
  LatLng _targetFor(GeoPoint at) {
    final dy = _pinTipY - _mapCentreY;
    return LatLng(at.latitude + dy * _mpp / 111320, at.longitude);
  }

  // ---- the pin: lifts while the map moves, snaps when it stops ----

  void _onMoveStarted() {
    _moving = true;
    if (!kIsWeb) _lift.forward();
  }

  void _onMove(CameraPosition p) {
    if (!_moving) _onMoveStarted();
    setState(() {
      _target = p.target;
      _zoom = p.zoom;
    });
  }

  void _onIdle() {
    if (!_moving) return;
    _moving = false;
    _lift.reverse();
    snapToNearest();
  }

  /// The pin can only land on an allowed point: the nearest one.
  void snapToNearest() {
    final near = widget.airport.nearest(pinGround);
    final i = _points.indexOf(near);
    if (i != _selected) {
      _wheelFromMap = true;
      setState(() => _selected = i);
      if (_wheel.hasClients) _jumpWheel(i);
      _wheelFromMap = false;
    }
    _moveCameraTo(near);
  }

  /// Test and stand-in hook: the rider dragged the map so that [ground] is
  /// under the pin; the camera follows and the pin snaps on idle.
  void dragPinTo(GeoPoint ground) {
    _onMoveStarted();
    final dy = _pinTipY - _mapCentreY;
    setState(
      () => _target = LatLng(
        ground.latitude + dy * _mpp / 111320,
        ground.longitude,
      ),
    );
    _onIdle();
  }

  void _moveCameraTo(AirportPoint p) {
    final t = _targetFor(p.at);
    setState(() => _target = t);
    _map?.animateCamera(CameraUpdate.newLatLng(t));
  }

  void choose(AirportPoint p) {
    final i = _points.indexOf(p);
    if (i < 0) return;
    setState(() => _selected = i);
    if (_wheel.hasClients && _wheel.selectedItem % _points.length != i) {
      _jumpWheel(i);
    }
    _moveCameraTo(p);
  }

  void _jumpWheel(int i) => _wheel.jumpToItem(
    AirportTerminalWheel.rawFor(
      _wheel.selectedItem,
      i,
      _points.length,
      loops: false,
    ),
  );

  int _wheelAt = -1;

  void _onWheel(int i) {
    // One tick per row passed (a fast flick can pass two in one frame).
    final from = _wheelAt < 0 ? _selected : _wheelAt;
    _wheelAt = i;
    AirportTerminalWheelTick.run(rows: (i - from).abs());
    if (_wheelFromMap || i == _selected) return;
    setState(() => _selected = i);
    _moveCameraTo(_points[i]);
  }

  Future<void> _onAirline(AirportAirline a) async {
    if (a.pointIds.length == 1) {
      final p = widget.airport.point(a.pointIds.single);
      if (p != null) choose(p);
      return;
    }
    final p = await showAirlineTerminalPopup(context, widget.airport, a);
    if (p != null && mounted) choose(p);
  }

  void _confirm() {
    if (_handedOn) return;
    AirportPlaceMemory.remember(selected);
    final onConfirm = widget.onConfirm;
    if (onConfirm == null) return Navigator.of(context).pop(selected);
    setState(() => _handedOn = true);
    onConfirm(selected);
  }

  /// The choice went to [AirportTerminalPage.onConfirm].
  bool _handedOn = false;

  // ---- layout ----

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    _size = media.size;
    if (!_fitted && _size.height > 0) {
      _fitted = true;
      _zoom = _fitZoom();
      _target = _targetFor(selected.at);
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(child: _mapView(context)),
          ..._pointDots(),
          Positioned(
            key: const ValueKey('airport-pin-slot'),
            top: _pinTipY - pickupPinTipOffset,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: PickupPin(
                  key: const ValueKey('airport-pin'),
                  lift: _pinDrop,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('airport-back-slot'),
            top: media.padding.top + 8,
            left: 16,
            child: MoveraIconButton.round(
              key: const ValueKey('airport-back'),
              icon: Icons.arrow_back_rounded,
              onPressed: () => Navigator.of(context).maybePop(),
              label: context.l10n.airportBack,
            ),
          ),
          Positioned(
            key: const ValueKey('airport-sheet-slot'),
            left: 0,
            right: 0,
            bottom: 0,
            // L-PIN-COVERED-320: never lower than what the sheet's heading,
            // Confirm and the line under it need (on 320 x 568 the 36 %
            // stop was 10 pt short and Confirm left the screen).
            child: AirportSheetSlot(
              height: _size.height * _share,
              maxHeight: _size.height * AirportTerminalPage.maxShare,
              onRaised: _raisedTo,
              child: _sheet(context),
            ),
          ),
        ],
      ),
    );
  }

  /// The slot made the sheet taller than [_share]: the share follows, so
  /// the pin and the dots stand in the map left above the sheet.
  void _raisedTo(double height) {
    if (!mounted || _size.height <= 0) return;
    final share = height / _size.height;
    if (share <= _share + 0.0005) return;
    setState(() => _share = share);
  }

  Widget _mapView(BuildContext context) {
    final initial = CameraPosition(target: _target, zoom: _zoom);
    final callbacks = AirportMapCallbacks(
      onCreated: (c) => _map = c,
      onMoveStarted: _onMoveStarted,
      onMove: _onMove,
      onIdle: _onIdle,
    );
    final build = widget.mapBuilder;
    return LogoOverSheet(
      height: _size.height,
      covered: () => _size.height * _share,
      builder: (context, padding) => build != null
          ? build(context, initial, callbacks)
          : CustomGoogleMap(
              livePadding: padding,
              key: const ValueKey('airport-map'),
              initialPosition: initial,
              tiltWithZoom: false,
              // The flat-map maths takes up on screen as north (as Set pickup).
              rotateGesturesEnabled: false,
              onMapCreated: callbacks.onCreated,
              onCameraMoveStarted: callbacks.onMoveStarted,
              onCameraMove: callbacks.onMove,
              onCameraIdle: callbacks.onIdle,
            ),
    );
  }

  /// The allowed points: small grey dots with their short labels.
  /// Coordinator 2026-12-14: the selected point has no label next to the
  /// pin (its name is in the sheet); a label is drawn only where it fits
  /// inside the map and touches no other label, dot or the pin, first on
  /// the right of its dot, else on the left; otherwise the dot stands alone.
  List<Widget> _pointDots() {
    if (_size == Size.zero) return const [];
    final style = airportText(
      12.5,
      w: FontWeight.w600,
      c: const Color(0xFF4B5563),
    );
    final shown = <(int, Offset)>[
      for (final (i, p) in _points.indexed)
        if (i != _selected || _moving)
          if (_screenOf(p.at) case final at
              when at.dy > 6 &&
                  at.dy < _sheetTop - 6 &&
                  at.dx > 6 &&
                  at.dx < _size.width - 6)
            (i, at),
    ];
    final pinTop = _pinTipY - pickupPinTipOffset;
    final blocked = <Rect>[
      Rect.fromLTRB(
        _size.width / 2 - 24,
        pinTop - 6,
        _size.width / 2 + 24,
        _pinTipY + 4,
      ),
      for (final (_, at) in shown)
        Rect.fromCenter(center: at, width: 14, height: 14),
    ];
    final map = Rect.fromLTRB(2, 2, _size.width - 2, _sheetTop - 2);
    final labels = <int, (Offset, String)>{};
    for (final (i, at) in shown) {
      final text = _short(_points[i].label);
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final w = painter.width;
      final h = painter.height;
      painter.dispose();
      for (final left in [at.dx + 10, at.dx - 10 - w]) {
        final r = Rect.fromLTWH(left, at.dy - h / 2, w, h).inflate(2);
        if (!map.contains(r.topLeft) || !map.contains(r.bottomRight)) {
          continue;
        }
        if (blocked.any((b) => b.overlaps(r))) continue;
        blocked.add(r);
        labels[i] = (Offset(left, at.dy - h / 2), text);
        break;
      }
    }
    return [
      for (final (i, at) in shown)
        Positioned(
          key: ValueKey('airport-dot-slot-${_points[i].pointId}'),
          left: at.dx - 6,
          top: at.dy - 6,
          child: IgnorePointer(
            child: Container(
              key: ValueKey('airport-dot-${_points[i].pointId}'),
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF8E959B),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ),
      for (final MapEntry(key: i, value: (at, text)) in labels.entries)
        Positioned(
          key: ValueKey('airport-dot-label-slot-${_points[i].pointId}'),
          left: at.dx,
          top: at.dy,
          child: IgnorePointer(
            child: Text(
              text,
              key: ValueKey('airport-dot-label-${_points[i].pointId}'),
              style: style,
            ),
          ),
        ),
    ];
  }

  static String _short(String label) =>
      label.replaceFirst(RegExp(r'^(Terminals?|Orly) '), '');

  Widget _sheet(BuildContext context) {
    final a = widget.airport;
    final head = GestureDetector(
      key: const ValueKey('airport-sheet-handle'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) => setState(
        () => _share = (_share - d.delta.dy / _size.height).clamp(
          AirportTerminalPage.minShare,
          AirportTerminalPage.maxShare,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE3E6E8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(a.title, style: airportText(20, w: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(
            context.l10n.airportSubtitle(a.city),
            style: airportText(13.5, c: airportMuted),
          ),
          const SizedBox(height: 16),
          AirportModeSwitch(
            airline: _airline,
            onChanged: (v) => setState(() => _airline = v),
          ),
          const SizedBox(height: 14),
        ],
      ),
    );
    return Container(
      key: const ValueKey('airport-sheet'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            head,
            Expanded(
              // The wheel or the list takes what is left, down to nothing:
              // it does not count in the sheet's lowest height.
              child: _AnyHeight(
                child: _airline
                    ? Column(
                        children: [
                          AirlineSearchField(
                            controller: _search,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: AirlineList(
                              airport: a,
                              query: _search.text,
                              onTap: _onAirline,
                            ),
                          ),
                        ],
                      )
                    : ClipRect(
                        child: OverflowBox(
                          minHeight: 180,
                          maxHeight: 180,
                          child: AirportTerminalWheel(
                            controller: _wheel,
                            points: _points,
                            selected: _selected,
                            onChanged: _onWheel,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            AirportConfirmButton(
              key: const ValueKey('airport-confirm'),
              onPressed: _confirm,
              busy: _handedOn,
            ),
            if (widget.onUseCurrentLocation case final useLocation?)
              Center(
                child: TextButton(
                  key: const ValueKey('airport-use-location'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    useLocation();
                  },
                  child: Text(
                    context.l10n.useCurrentLocation,
                    style: airportText(14, w: FontWeight.w500, c: airportMuted),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The wheel's tick (sound + light haptic); tests count it.
class AirportTerminalWheelTick {
  AirportTerminalWheelTick._();
  static int count = 0;
  static void run({int rows = 1}) {
    if (rows <= 0) return;
    count += rows;
    AirportTerminalWheel.tick();
  }
}

/// L-PIN-COVERED-320: the airport sheet's slot. The sheet is [height] high,
/// or taller when its content needs more (its lowest intrinsic height),
/// never more than [maxHeight]. When it had to be taller, [onRaised] gets
/// the height after the frame, so the page's share can follow.
class AirportSheetSlot extends SingleChildRenderObjectWidget {
  const AirportSheetSlot({
    super.key,
    required this.height,
    required this.maxHeight,
    required this.onRaised,
    super.child,
  });

  final double height;
  final double maxHeight;
  final ValueChanged<double> onRaised;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSheetSlot(height, maxHeight, onRaised);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    final render = renderObject as _RenderSheetSlot;
    render
      ..wanted = height
      ..maxHeight = maxHeight
      ..onRaised = onRaised;
  }
}

class _RenderSheetSlot extends RenderProxyBox {
  _RenderSheetSlot(this._wanted, this._maxHeight, this.onRaised);

  double _wanted;
  set wanted(double v) {
    if (v == _wanted) return;
    _wanted = v;
    markNeedsLayout();
  }

  double _maxHeight;
  set maxHeight(double v) {
    if (v == _maxHeight) return;
    _maxHeight = v;
    markNeedsLayout();
  }

  ValueChanged<double> onRaised;

  @override
  void performLayout() {
    final child = this.child!;
    final width = constraints.maxWidth;
    final needed = child.getMinIntrinsicHeight(width);
    final height = math.min(math.max(_wanted, needed), _maxHeight);
    child.layout(
      BoxConstraints.tight(Size(width, height)),
      parentUsesSize: true,
    );
    size = constraints.constrain(child.size);
    if (height > _wanted + 0.5) {
      final raised = height;
      SchedulerBinding.instance.addPostFrameCallback((_) => onRaised(raised));
    }
  }
}

/// A box that counts for nothing in its parent's intrinsic height: the
/// wheel and the airline list take what is left of the sheet.
class _AnyHeight extends SingleChildRenderObjectWidget {
  const _AnyHeight({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAnyHeight();
}

class _RenderAnyHeight extends RenderProxyBox {
  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;
}

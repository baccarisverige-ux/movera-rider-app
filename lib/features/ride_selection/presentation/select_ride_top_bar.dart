part of 'select_ride.dart';

extension _SelectRideTopBar on _SelectRideState {
  /// Height of the back-and-address bar over the map, under the status bar
  /// (job 7 idea 2: measured, 76 on the first frame).
  double get _searchBarObstruction =>
      selectRideTopObstruction(_searchBarHeight);

  void _onSearchBarHeight(double height) {
    if (!mounted || height == _searchBarHeight) return;
    final before = _searchBarObstruction;
    // ignore: invalid_use_of_protected_member
    setState(() => _searchBarHeight = height);
    // One re-fit when the covered top changes (a via line, the notice).
    if (_searchBarObstruction != before) unawaited(_fitRoute());
  }

  /// Fable F: the LOW card's measured height; the low stop follows it, so
  /// its green frame is never cut (a debt or fee line, large text). A sheet
  /// resting at the low stop moves with it.
  void _onLowCardHeight(double height) {
    if (!mounted || height == _lowCardHeight) return;
    _onLowStopPart(() => _lowCardHeight = height);
  }

  /// Fable risk: the footer's measured height (large text).
  void _onFooterHeight(double height) {
    if (!mounted || height == _footerMeasured) return;
    _onLowStopPart(() => _footerMeasured = height);
  }

  /// A part of the low stop changed size: the stops follow, and a sheet
  /// resting at the low stop stays on it.
  void _onLowStopPart(VoidCallback change) {
    final media0 = _media;
    final px = _sheetController.isAttached ? _sheetController.pixels : null;
    final pending = _stopRefitToLow;
    final atLow = pending ?? _sheetSlide.value < 0.01;
    // A sheet resting at the middle stays on it too (the stop moved).
    final atMid =
        pending == false ||
        (pending == null &&
            media0 != null &&
            px != null &&
            (px - _midSheet(media0)).abs() < 0.5);
    // ignore: invalid_use_of_protected_member
    setState(change);
    // The stops moved: the slide (0 at LOW .. 1 at FULL) is measured
    // against them again, also when the sheet's pixels stay (a MIDDLE held
    // under FULL does not move with LOW).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncSheetSlide();
    });
    if (!atLow && !atMid) return;
    _stopRefitToLow = atLow;
    if (pending != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final toLow = _stopRefitToLow ?? true;
      _stopRefitToLow = null;
      final media = _media;
      if (!mounted || media == null || !_sheetController.isAttached) return;
      final stop = toLow ? _minSheet(media) : _midSheet(media);
      _sheetController.jumpTo(_fractionOf(stop, media));
    });
  }

  /// The "+" shows while the route has room for one more stop, and never
  /// while a booking is in flight (Fable review item 2).
  bool get _canAddStop {
    if (widget.onAddStop == null || _addStopAsked || _bookingInFlight) {
      return false;
    }
    final stops = widget.stops.where((s) => s.trim().isNotEmpty).length;
    return stops < (_zoneConfig?.maxStops ?? ZoneDefaults.maxStops);
  }

  void _askAddStop() {
    final onAddStop = widget.onAddStop;
    if (onAddStop == null || _addStopAsked || _bookingInFlight) return;
    _addStopAsked = true;
    onAddStop();
    // Fable (cause 6): the caller may open Plan your ride over this screen
    // at once; it then stays under it (closing with no change shows it
    // again, "+" working). Otherwise it closes, as before.
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      Navigator.pop(context);
    } else {
      _addStopAsked = false;
    }
  }

  /// The top bar over the map (job 7 idea 2: measured for the camera).
  Widget _topBarLayer(MediaQueryData media, CategoriesSplit? split) {
    // New rider design (owner 2027-01-02): it stays in its place at every
    // stop; at full it is darker with the map ([_shadeLayer]).
    return Positioned(
      top: media.padding.top + selectRideTopBoxGap,
      left: 17,
      right: 16,
      child: categoriesSplitHeader(
        split,
        media,
        PointerInterceptor(
          child: _BarHeightProbe(
            onHeight: _onSearchBarHeight,
            child: _searchBar(),
          ),
        ),
        barHeight: _searchBarObstruction,
      ),
    );
  }

  /// New rider design: the map and the top box are 31 % darker behind the
  /// sheet at full, in step with the sheet from the middle stop on. Only a
  /// shade: a tap goes through it.
  Widget _shadeLayer(MediaQueryData media) => Positioned.fill(
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: _sheetSlide,
        builder: (context, _) {
          final up = _aboveMiddle(_midValue(media), _sheetSlide.value);
          if (up <= 0) return const SizedBox.shrink();
          return ColoredBox(
            key: const ValueKey('select-ride-map-shade'),
            color: Colors.black.withValues(alpha: _v38MapShade * up),
          );
        },
      ),
    ),
  );
}

/// Job 7 idea 2: reports the top bar's height after each layout that
/// changes it, so the camera's top obstruction follows the real bar.
class _BarHeightProbe extends SingleChildRenderObjectWidget {
  const _BarHeightProbe({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBarHeightProbe(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBarHeightProbe renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderBarHeightProbe extends RenderProxyBox {
  _RenderBarHeightProbe(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    SchedulerBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

part of 'home.dart';

/// Home's sheet (owner, "New rider design"): one page that is shown more and
/// more. All measures are design points ([HomeDesign.s]), counted from the
/// sheet's top edge.
///
/// - LOW: the grab line and "Where to?".
/// - MIDDLE: the top row (Home / Work / + New) comes in over "Where to?",
///   the address card under it.
/// - Full: the whole page. The top row stays; what is under it scrolls, and
///   runs on behind the glass bar.
extension _HomeCollapsedSheet on _HomeState {
  Widget _premiumCollapsedSheet({
    required double sheetHeight,
    required double toFull,
    required String handleLabel,
    required Widget toggleHandle,
    required Widget topRow,
    required Widget whereToCard,
    required Widget addressCard,
    required Widget below,
  }) {
    final s = HomeDesign.s;
    final low = _sheetLowPixels;
    // 0 at LOW, 1 from MIDDLE.
    final up = low == null
        ? 1.0
        : HomeDesign.clamp01((sheetHeight - low) / (_sheetMinPixels - low));
    final tucked = up <= .01;
    final rowSeen = HomeDesign.clamp01((up - .6) / .38);
    final restSeen = HomeDesign.clamp01((up - .08) / .5);
    // At full the top row stands level with the menu button.
    final top = (_capsuleTop - s(16)) * toFull;
    final line = top + HomePlaceTabs.height * up;
    final side = s(16.3) + (HomeDesign.side - s(16.3)) * up;
    final pill = PremiumTopActions.visibleWidth + s(16.3) + s(8);
    return Container(
      key: const ValueKey('home-sheet-surface'),
      decoration: HomeSheetEdge.decorationFor(toFull),
      child: HorizontalSwipe(
        // Step 6: the sheet swipe selects Payment through the tab state,
        // not while Where to? or a route flow is open (as before).
        onSwipeLeft: () {
          if (_destinationSheetOpen || _routeFlowOpen) return;
          _selectTab(HomeTabs.payment);
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // At LOW the ground gets a little greyer toward the bar.
            if (up < 1)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: sheetHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 1 - up,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(gradient: HomeSheetEdge.ground),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              top: line,
              bottom: 0,
              child: ClipRect(
                key: const ValueKey('home-sheet-content-clip'),
                child: _UnderBar(
                  // The bar's own place takes drags for the sheet, never a
                  // tap on what lies behind the glass.
                  bar: () => _barRect,
                  child: _sheetContentHost(
                    toFull,
                    Column(
                      key: _sheetContentKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: s(24) - s(14) * up),
                        if (_promotion case final promotion?)
                          Padding(
                            padding: EdgeInsets.fromLTRB(side, 0, side, s(10)),
                            child: KeyedSubtree(
                              key: _promotionKey,
                              child: PromotionTicket(
                                promotion: promotion,
                                flat: true,
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: side),
                          child: whereToCard,
                        ),
                        IgnorePointer(
                          ignoring: tucked,
                          child: ExcludeSemantics(
                            excluding: tucked,
                            child: Opacity(
                              opacity: restSeen,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      HomeDesign.side,
                                      s(14),
                                      HomeDesign.side,
                                      s(26),
                                    ),
                                    child: addressCard,
                                  ),
                                  below,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The top row and the line under it.
            Positioned(
              left: 0,
              right: 0,
              top: top - s(10) * (1 - up),
              height: HomePlaceTabs.height,
              child: IgnorePointer(
                ignoring: rowSeen < .6,
                child: ExcludeSemantics(
                  excluding: rowSeen < .6,
                  child: Opacity(
                    opacity: rowSeen,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 1,
                          child: ValueListenableBuilder<double>(
                            valueListenable: _bodyScroll,
                            builder: (context, y, _) => ColoredBox(
                              key: const ValueKey('home-top-line'),
                              color: Color.lerp(
                                HomeDesign.line,
                                HomeDesign.lineScrolled,
                                HomeDesign.clamp01(y / 14) * toFull,
                              )!,
                            ),
                          ),
                        ),
                        Positioned.fill(
                          right: pill * HomeDesign.clamp01((toFull - .7) / .3),
                          child: topRow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The grab line. Its 48 x 44 target may reach into the row below
            // it, but there the row's own tap wins. It fades out toward full;
            // there a screen reader can still lower the sheet with it.
            Positioned(
              top: top + s(11) - 22,
              left: 0,
              right: 0,
              child: Center(
                child: Semantics(
                  container: true,
                  button: true,
                  label: handleLabel,
                  onTap: _sheetHandleAction,
                  child: ExcludeSemantics(
                    child: IgnorePointer(
                      ignoring: toFull >= .6,
                      child: Opacity(
                        opacity: 1 - HomeDesign.clamp01(toFull / .6),
                        child: _HitAbove(cut: 11 + s(13), child: toggleHandle),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The menu button's top, and the top row's place beside it at full.
  double get _capsuleTop => ResSize.h * PremiumTopActions.topDesign;

  /// The bar's place on the screen: Apple's glass where it is measured, else
  /// the drawn bar.
  Rect get _barRect {
    final glass = NativeGlassTabBar.glassRect.value;
    if (glass != null && NativeGlassTabBar.glassShown.value) return glass;
    final screen = MediaQuery.sizeOf(context);
    return Rect.fromLTWH(
      (screen.width - HomeGlassBar.width) / 2,
      screen.height -
          HomeSheetScroll.barTopFromBottom(
            MediaQuery.paddingOf(context).bottom,
          ),
      HomeGlassBar.width,
      HomeGlassBar.height,
    );
  }

  /// The page under the top row: it scrolls only while the sheet rests at
  /// full, so below full every drag moves the sheet. Leaving full, a
  /// scrolled page glides back to its start with the sheet.
  Widget _sheetContentHost(double toFull, Widget content) {
    if (_sheetScrolls) {
      return NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical) {
            _bodyScroll.value = n.metrics.pixels;
          }
          return false;
        },
        child: HomeSheetScroll(child: content),
      );
    }
    final back = _bodyScroll.value * HomeDesign.clamp01((toFull - .4) / .6);
    return OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: 0,
      maxHeight: double.infinity,
      child: back <= 0
          ? content
          : Transform.translate(offset: Offset(0, -back), child: content),
    );
  }
}

extension _HomeSheetFitting on _HomeState {
  /// Measured after a frame: the two boxes the stops are made of, and
  /// whether the page is taller than its room.
  void _scheduleSheetFit() {
    if (_fitScheduled) return;
    _fitScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitScheduled = false;
      if (!mounted) return;
      _fitSheetContent();
    });
  }

  void _fitSheetContent() {
    double? heightOf(GlobalKey key) {
      final box = key.currentContext?.findRenderObject();
      return box is RenderBox && box.hasSize ? box.size.height : null;
    }

    final search = heightOf(_whereToCardKey);
    final card = heightOf(_addressCardKey);
    final page = heightOf(_sheetContentKey);
    if (search == null || card == null || page == null) return;
    // STEP 1 (Fable, APPLEBAR GO): no measure while Home is covered,
    // offstage or under a route in transition.
    if (!_homeMeasurable) {
      // And the frame after: the route's last transition frame.
      _measureQuiet = 2;
      return;
    }
    if (_measureQuiet > 0) {
      _measureQuiet--;
      _scheduleSheetFit();
      return;
    }
    final promotion = _promotion == null ? null : heightOf(_promotionKey);
    final measured = (
      search: search,
      card: Home.debugDownMeasure?.call(card) ?? card,
      promotion: promotion == null ? 0.0 : promotion + HomeDesign.s(10),
    );
    // A box taller than the screen is no measure (seen as a flow closed).
    final screen = MediaQuery.sizeOf(context).height;
    if (measured.search > screen || measured.card > screen) return;
    final room = screen - _capsuleTop + HomeDesign.s(16) - HomePlaceTabs.height;
    final overflows =
        page + HomeSheetScroll.pageEnd(MediaQuery.paddingOf(context).bottom) >
        room + .5;
    final old = _sheetBoxes;
    final same =
        old != null &&
        (old.search - measured.search).abs() < .5 &&
        (old.card - measured.card).abs() < .5 &&
        (old.promotion - measured.promotion).abs() < .5;
    if (!same || overflows != _contentOverflows) {
      final oldMiddle = _sheetMinPixels;
      final oldLow = _sheetLowPixels;
      // ignore: invalid_use_of_protected_member
      setState(() {
        if (!same) _sheetBoxes = measured;
        _contentOverflows = overflows;
      });
      if (!same) {
        _reseatLowFrom(oldMiddle, oldLow);
        // The stops moved under a sheet that stands still (the recent
        // addresses came after the first measure): read again if it is open.
        _syncHomeSheetState();
      }
      return;
    }
    // Read the same again: Home can now make its one move to LOW (owner
    // 2026-12-10, [Home.opensAtLow]).
    _openAtLowOnce();
  }

  /// Home is on screen, current and still: no route above it or sliding
  /// over it, not covered by the tab layer or the menu, tickers on.
  bool get _homeMeasurable {
    if (_routeFlowOpen ||
        _homeCovered.value ||
        !TickerMode.valuesOf(context).enabled) {
      return false;
    }
    final flow = _flowRoute;
    if (flow != null) {
      final status = flow.animation?.status;
      if (flow.isActive ||
          (status != null && status != AnimationStatus.dismissed)) {
        return false;
      }
      _flowRoute = null;
    }
    final route = ModalRoute.of(context);
    if (route == null) return true;
    if (!route.isCurrent) return false;
    final status = route.secondaryAnimation?.status;
    return status == null || status == AnimationStatus.dismissed;
  }
}

/// The Home sheet's space round "Where to?" at LOW, in design points.
abstract final class HomeSheetGap {
  /// Sheet top edge to "Where to?".
  static const double collapsed = 24;

  /// "Where to?" to the bar's top edge.
  static const double overBar = 15;
}

/// Takes hits only above [cut] (local px): below it the row under the
/// grab line keeps its own taps.
class _HitAbove extends SingleChildRenderObjectWidget {
  const _HitAbove({required this.cut, super.child});

  final double cut;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitAbove(cut);

  @override
  void updateRenderObject(BuildContext context, _RenderHitAbove renderObject) {
    renderObject.cut = cut;
  }
}

class _RenderHitAbove extends RenderProxyBox {
  _RenderHitAbove(this.cut);

  double cut;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (position.dy > cut) return false;
    return super.hitTest(result, position: position);
  }
}

/// Takes no touch inside [bar] (a place on the screen): what lies behind the
/// glass bar is seen, not tapped. The sheet under it still gets the drag.
class _UnderBar extends SingleChildRenderObjectWidget {
  const _UnderBar({required this.bar, super.child});

  final Rect Function() bar;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderUnderBar(bar);

  @override
  void updateRenderObject(BuildContext context, _RenderUnderBar renderObject) {
    renderObject.bar = bar;
  }
}

class _RenderUnderBar extends RenderProxyBox {
  _RenderUnderBar(this.bar);

  Rect Function() bar;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (bar().contains(localToGlobal(position))) return false;
    return super.hitTest(result, position: position);
  }
}

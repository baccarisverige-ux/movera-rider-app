part of 'home.dart';

extension _HomeCollapsedSheet on _HomeState {
  Widget _premiumCollapsedSheet(
    double sheetProgress,
    double detailProgress,
    double sheetHeight, {
    required double toFull,
    required String handleLabel,
    required Widget toggleHandle,
    required Widget whereToCard,
    required Widget Function(double reveal) savedPlacesContent,
    required Widget detailContent,
  }) {
    final promotion = _promotion;
    // The tab bar floats on Home's root Stack (Fable step 4, see
    // home_tab_bar.dart); the content still ends above it.
    final inset = MediaQuery.paddingOf(context).bottom;
    final placesReveal = Curves.easeOutCubic.transform(
      ((sheetProgress - 0.25) / 0.75).clamp(0.0, 1.0),
    );
    // v3e (approved mockup): the detail is fully shown from the high stop.
    final detailReveal = Curves.easeOutCubic.transform(
      ((detailProgress - 0.1) / 0.4).clamp(0.0, 1.0),
    );
    // APPLEBAR 1.3: the promotion row shows at the down stop and fades out
    // on the way to full.
    final ticketVisible = 1 - Curves.easeOutCubic.transform(toFull);
    // HOME-LOW-STOP-TUCK (owner 2026-12-08): between MIDDLE and LOW the row
    // and the Plan ahead card move up behind "Where to?" 1:1 with the
    // sheet, clipped at its bottom edge.
    final low = _sheetLowPixels;
    final tuckRoom = low == null ? 0.0 : _sheetMinPixels - low;
    final tuck = (_sheetMinPixels - sheetHeight).clamp(0.0, tuckRoom);
    final tucked = tuckRoom > 0 && tuck >= tuckRoom - 0.5;
    // The sheet's content ends just above the pill's visible top (the bar is
    // drawn at 84% from its bottom edge), after a soft fade. At LOW only
    // "Where to?" is there, and its soft shadow may fall down to the pill.
    final contentEnd =
        sheetHeight -
        HomeSheetScroll.contentEndFromBottom(inset) +
        (tucked ? 24 : 0);
    // UI-4: the toggle handle's target is 12 px taller than the 32 px it
    // used to be; half comes out of the padding above, half out of the gap.
    //   (handleLift = math.min(6.0, ResSize.h * 11), used below.)
    // Home sheet v3e step 2 (owner-approved 2026-12-04): at the low stop
    // the sheet's top edge sits [HomeSheetGap.collapsed] pt above the first
    // row (Where to?, or the promotion row above it), with the grab line
    // centred in that space. From the low to the middle stop the space grows
    // back to the round 4 spacing, so the middle stop and up are unchanged.
    // Before APPLEBAR 1.3 the gap grew from the low to the middle stop:
    //   roomy = ResSize.h * 11 - handleLift + 44
    //       + math.max(0.0, ResSize.h * 12 + handleLift - 12);
    //   gapBelowFull = collapsed + (roomy - collapsed) * sheetProgress.
    // APPLEBAR 1.3: no middle stop any more; the down stop keeps the 23 pt
    // gap and eases straight to full's.
    final gapBelowFull = HomeSheetGap.collapsed;
    // v3e step 3: from stop 3 to full the space eases to the top capsule's
    // bottom + 18, so "Where to?" sits clearly below it on the full page.
    // The capsule's bottom comes from the constants that place it.
    final capsuleBottom =
        ResSize.h * PremiumTopActions.topDesign +
        PremiumTopActions.visibleHeight;
    final gap =
        gapBelowFull +
        (capsuleBottom + HomeSheetGap.belowCapsule - gapBelowFull) * toFull;
    // v3e: 22 pt top corners and a soft shadow, easing to a plain page
    // between the high stop and full (HomeSheetEdge).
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
        child: SafeArea(
          top: false,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Owner 2026-12-03 ("The content inside the sheet must show
              // only above the tab bar"): the sheet's content ends a small
              // gap above the floating pill, with a soft fade; nothing
              // scrolls under, behind or below the bar.
              ClipRect(
                key: const ValueKey('home-sheet-content-clip'),
                clipper: _ContentAboveBar(contentEnd),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) {
                    final end = (contentEnd / rect.height).clamp(0.0, 1.0);
                    // APPLEBAR 1.3: the clear 12 pt white gap above the bar
                    // separates the content; the soft fade is drawn only
                    // where content is cut (the 65 % cap at the down stop, or
                    // a page that scrolls at full).
                    // Fable (TestFlight 48037822004): never at the short
                    // stop, where the content end is the pills' own bottom
                    // (the card below is clipped whole, nothing is cut).
                    final fadeShare = _downShort && toFull < 1 || tuck > 0
                        ? 0.0
                        : (_downCapped && toFull < 1) || _contentOverflows
                        ? 1.0
                        : 0.0;
                    final fade =
                        (ResSize.h *
                                HomeSheetScroll.fade *
                                fadeShare /
                                rect.height)
                            .clamp(0.0, end);
                    return LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, end - fade, end, 1],
                      colors: const [
                        Color(0xFFFFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x00FFFFFF),
                        Color(0x00FFFFFF),
                      ],
                    ).createShader(rect);
                  },
                  // v3e step 4: a plain column (no scroll view), so a drag
                  // on the content moves the sheet one stop like any other
                  // drag. Only when the page cannot fit even at its smallest
                  // sizes (large text) and the sheet rests at full does it
                  // scroll (HomeSheetScroll, the sheet's primary controller).
                  child: _sheetContentHost(
                    KeyedSubtree(
                      key: _sheetContentKey,
                      child: HomeSheetFit(
                        shrink: _fitShrink,
                        pictureCut: _downPictureCut,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            HomeSheetLayout.sideMargin,
                            gap,
                            HomeSheetLayout.sideMargin,
                            ResSize.h * 7,
                          ),
                          child: Column(
                            key: _fitColumnKey,
                            children: [
                              if (promotion != null)
                                IgnorePointer(
                                  ignoring: ticketVisible < 0.6,
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    heightFactor: ticketVisible,
                                    child: Opacity(
                                      opacity: ticketVisible,
                                      child: Transform.translate(
                                        offset: Offset(
                                          0,
                                          -10 * (1 - ticketVisible),
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            bottom: ResSize.h * 10,
                                          ),
                                          // Owner round 1: the "simple row" here;
                                          // the ride list keeps the ticket.
                                          child: PromotionTicket(
                                            promotion: promotion,
                                            flat: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              whereToCard,
                              _Tuck(
                                tuck: tuck,
                                hidden: tucked,
                                child: Column(
                                  children: [
                                    IgnorePointer(
                                      ignoring: sheetProgress < 0.92,
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        heightFactor: sheetProgress,
                                        child: KeyedSubtree(
                                          key: _fitSavedKey,
                                          child: KeyedSubtree(
                                            key: const ValueKey(
                                              'home-saved-places-row',
                                            ),
                                            child: savedPlacesContent(
                                              placesReveal,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    IgnorePointer(
                                      ignoring: detailProgress < 0.92,
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        heightFactor: detailProgress,
                                        child: Opacity(
                                          opacity: detailReveal,
                                          child: Transform.translate(
                                            offset: Offset(
                                              0,
                                              12 * (1 - detailReveal),
                                            ),
                                            child: Padding(
                                              key: _fitDetailKey,
                                              padding: EdgeInsets.only(
                                                top: HomeSheetLayout.sectionGap,
                                              ),
                                              child: detailContent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // v3e step 2: the grab line, centred in the gap above the
              // first row. Its 48 x 44 target may reach into the card's top
              // edge, but inside the card the card's own tap wins.
              Positioned(
                top: gap / 2 - 22,
                left: 0,
                right: 0,
                child: Center(
                  // v3e step 3: it fades out toward full; at full it is not
                  // painted or tappable, but a screen reader can still
                  // lower the sheet with it.
                  child: Semantics(
                    container: true,
                    button: true,
                    label: handleLabel,
                    onTap: _sheetHandleAction,
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        ignoring: toFull >= 1,
                        child: Opacity(
                          opacity: (1 - toFull).clamp(0.0, 1.0),
                          child: _HitAbove(
                            cut: gap - (gap / 2 - 22),
                            child: toggleHandle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension _HomeSheetFitting on _HomeState {
  /// v3e step 4: the content without a scroll view, or (large text that
  /// cannot fit, resting at full) inside HomeSheetScroll.
  Widget _sheetContentHost(Widget content) {
    if (_sheetScrolls) return HomeSheetScroll(child: content);
    return OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: 0,
      maxHeight: double.infinity,
      child: content,
    );
  }

  /// v3e step 4: fits the full page between the capsule (+ 18) and the
  /// content end above the tab bar. Measured after a frame: the fixed parts
  /// keep their size, the picture and the journey cards take what is left
  /// (HomeSheetFit), banners show only when they fit at normal text size.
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
    double heightOf(GlobalKey key) {
      final box = key.currentContext?.findRenderObject();
      return box is RenderBox && box.hasSize ? box.size.height : 0;
    }

    final card = heightOf(_whereToCardKey);
    if (card == 0) return;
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
    _measureLowStop();
    _measureDownStop();
    final media = MediaQuery.of(context);
    final inset = media.padding.bottom;
    final capsuleBottom =
        ResSize.h * PremiumTopActions.topDesign +
        PremiumTopActions.visibleHeight;
    final avail =
        media.size.height -
        HomeSheetScroll.contentEndFromBottom(inset) -
        // APPLEBAR 1.3: the 12 pt white gap above the bar replaces the soft
        // fade when the page fits; the fade is drawn only when it does not.
        (capsuleBottom + HomeSheetGap.belowCapsule);
    final bannerRow = AppScope.instance.content.banners.isEmpty
        ? 0.0
        : ContentBanners.height + 14;
    // The content at its largest sizes, without the banner row. The
    // promotion row has faded out at full and takes no height there, so it
    // is not counted (Fable, final read).
    final measured = card + heightOf(_fitSavedKey) + heightOf(_fitDetailKey);
    final base =
        measured +
        _fitShrink * HomeSheetFit.room -
        (_hideBanners ? 0 : bannerRow);
    final room = HomeSheetFit.room;
    final normalText = media.textScaler.scale(10) <= 10.01;
    // HOME-RECENT: the Recent rows counted at their natural height.
    final baseNatural = base + _recentHidden;
    final hideBanners =
        normalText && bannerRow > 0 && baseNatural + bannerRow - room > avail;
    final neededNatural = baseNatural + (hideBanners ? 0 : bannerRow);
    // HOME-RECENT (owner: only the Recent card scrolls, never the page, at
    // every text size): the rows take what is left and scroll inside it.
    var recent = _recentCap(neededNatural - room - avail);
    // A cap within 2 pt of the one shown is kept (the picture's measure
    // lags a frame; without this the cap would swing 1 pt back and forth).
    final shownCap = _recentListMax;
    final newCap = recent.cap;
    if (shownCap != null && newCap != null && (newCap - shownCap).abs() <= 2) {
      recent = (cap: shownCap, saved: recent.saved + newCap - shownCap);
    }
    if (recent.cap != _recentListMax) HomeRecentPlaces.noteCapChange();
    final needed = neededNatural - recent.saved;
    // With the rows capped, the picture is at its floor and the page fits.
    final capped = recent.cap != null;
    final shrink = capped ? 1.0 : ((needed - avail) / room).clamp(0.0, 1.0);
    final overflows = !capped && needed - room > avail + 0.5;
    if (hideBanners != _hideBanners) {
      AppLog.info(
        hideBanners
            ? 'home.sheet_fit.banners_hidden'
            : 'home.sheet_fit.banners_shown',
        extra: {
          'screen': '${media.size.width.round()}x${media.size.height.round()}',
          'neededPt': needed.round(),
          'availablePt': avail.round(),
        },
      );
    }
    if ((shrink - _fitShrink).abs() < 0.005 &&
        hideBanners == _hideBanners &&
        overflows == _contentOverflows &&
        recent.cap == _recentListMax) {
      return;
    }
    // ignore: invalid_use_of_protected_member
    setState(() {
      _fitShrink = shrink;
      _hideBanners = hideBanners;
      _contentOverflows = overflows;
      _recentListMax = recent.cap;
    });
    // APPLEBAR 1.3: the content changed size (banners, picture), so the
    // down stop is measured again on the next frame.
    _scheduleSheetFit();
  }
}

extension _HomeDownStop on _HomeState {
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

  /// HOME-LOW-STOP-TUCK: LOW is the column top to the "Where to?" bottom
  /// (with the promotion row above it), read while the promotion row is
  /// fully shown (at or below MIDDLE). "Where to?" never moves inside the
  /// sheet between LOW and MIDDLE, so the read holds at both. A change
  /// re-seats a sheet resting at LOW at the new LOW.
  void _measureLowStop() {
    final column = _fitColumnKey.currentContext?.findRenderObject();
    final where = _whereToCardKey.currentContext?.findRenderObject();
    if (column is! RenderBox || where is! RenderBox) return;
    if (!column.hasSize || !where.hasSize || !column.attached) return;
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    if (offset != null && offset > _sheetMinPixels + 1.5) return;
    final end = where
        .localToGlobal(Offset(0, where.size.height), ancestor: column)
        .dy;
    final old = _lowContentPx;
    if (old != null && (old - end).abs() < 0.5) return;
    final oldLowStop = _sheetLowPixels;
    // ignore: invalid_use_of_protected_member
    setState(() => _lowContentPx = end);
    _reseatLowFrom(_sheetMinPixels, oldLowStop);
  }

  /// APPLEBAR 1.3: the content column's top to the Plan ahead card's
  /// bottom, read while the sheet rests at (or before the first seat, is
  /// launched at) the down stop, where the promotion row is fully shown and
  /// nothing is moved by a transform. A change re-seats a sheet resting low.
  void _measureDownStop() {
    final column = _fitColumnKey.currentContext?.findRenderObject();
    final card = _planAheadKey.currentContext?.findRenderObject();
    if (column is! RenderBox || card is! RenderBox) return;
    if (!column.hasSize || !card.hasSize || !column.attached) return;
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    if (offset != null && (offset - _sheetMinPixels).abs() > 1.5) {
      // A re-seat to a new stop is on its way (1 ms): look again for a few
      // frames, so a pending shape is confirmed once the sheet is there.
      if (_downRetries > 0) {
        _downRetries--;
        _scheduleSheetFit();
      }
      return;
    }
    _downRetries = 10;
    final laidOut = card
        .localToGlobal(Offset(0, card.size.height), ancestor: column)
        .dy;
    final bottom = Home.debugDownMeasure?.call(laidOut) ?? laidOut;
    final saved = _fitSavedKey.currentContext?.findRenderObject();
    final chipsBottom = saved is RenderBox && saved.hasSize
        ? saved.localToGlobal(Offset(0, saved.size.height), ancestor: column).dy
        : bottom;
    // STEP 1: a measure taller than the screen is bogus (3675 pt seen on
    // 393x852 as the Schedule flow closed): rejected. Row
    // L-WHERE-TO-LARGE-TEXT: at large text (from 1.6, where the "Where to?"
    // box grows) the whole content can really be taller than the screen;
    // then the short stop is what the sheet uses, so that one is checked.
    final largeText =
        MediaQuery.textScalerOf(context).scale(1) >= WhereToCard.largeTextFrom;
    final checked = largeText ? math.min(bottom, chipsBottom) : bottom;
    if (_downUncappedPixels(checked) > MediaQuery.sizeOf(context).height) {
      return;
    }
    // The shape (Fable fix 1 + owner "Hide card on small phones", one rule
    // by fit): the whole card when it fits under the 65 % cap; else the
    // picture gives up the difference (down to its floor, on 812 pt screens
    // and up); else the short stop: Where to? + Home/Work/Add (+ the
    // promotion row), the card hidden below the content end until full.
    // The card height is linear in the picture, so one step lands on it.
    final over = _downUncappedPixels(bottom) - _downCapPixels;
    final want = _downPictureCut + over;
    final tallEnough = MediaQuery.sizeOf(context).height >= 812;
    final maxCut = math.max(0.0, HomeSheetFit.maxPictureCut(_fitShrink));
    final double cut;
    final bool short;
    if (want <= 0.5) {
      (cut, short) = (0.0, false);
    } else if (tallEnough && want <= maxCut) {
      (cut, short) = (want, false);
    } else {
      (cut, short) = (0.0, true);
    }
    final changes = (cut - _downPictureCut).abs() >= 0.5 || short != _downShort;
    if (changes) {
      // Only a shape seen on two frames in a row at the down stop is taken:
      // a sheet starting to move (a tap on the toggle lays out its content
      // for the climb in that frame) or places and the promotion loading
      // never flip it.
      final pending = _downCutPending;
      final shortPending = _downShortPending;
      // The first measure decides at once (before the first seat: no
      // flicker); later changes need two frames that agree.
      final first = _downContentPx == null;
      if (!first &&
          (pending == null ||
              (pending - cut).abs() >= 0.5 ||
              shortPending != short)) {
        _downCutPending = cut;
        _downShortPending = short;
        WidgetsBinding.instance.scheduleFrame();
        _scheduleSheetFit();
        return;
      }
      _downCutPending = null;
      _downShortPending = null;
      // ignore: invalid_use_of_protected_member
      setState(() {
        _downPictureCut = cut;
        _downShort = short;
      });
      AppLog.info(
        'home.sheet_down.shape',
        extra: {
          'screen':
              '${MediaQuery.sizeOf(context).width.round()}x'
              '${MediaQuery.sizeOf(context).height.round()}',
          'shape': short
              ? 'short (card hidden until full)'
              : cut > 0
              ? 'whole card, picture -${cut.toStringAsFixed(1)} pt'
              : 'whole card',
          'neededPt': _downUncappedPixels(bottom - _downPictureCut).round(),
          'capPt': _downCapPixels.round(),
        },
      );
      // The next frame measures the new layout and re-seats the stop.
      _scheduleSheetFit();
      return;
    }
    _downCutPending = null;
    _downShortPending = null;
    final end = short ? chipsBottom : bottom;
    final old = _downContentPx;
    if (old == null || (old - end).abs() >= 0.5) {
      final oldLow = _sheetMinPixels;
      // ignore: invalid_use_of_protected_member
      setState(() => _downContentPx = end);
      _reseatLowFrom(oldLow);
      return;
    }
    // The down stop read the same again: it is settled, so Home can now
    // make its one move to LOW (owner 2026-12-10, [Home.opensAtLow]).
    _openAtLowOnce();
  }
}

/// The Home sheet's gap above its first row at the low stop.
abstract final class HomeSheetGap {
  /// Sheet top edge to the first row (the approved v3e mockup), in pt.
  static const double collapsed = 23;

  /// At full: the top capsule's bottom to "Where to?", in pt.
  static const double belowCapsule = 18;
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

/// Clips the Home sheet's content to end above the floating tab bar (owner
/// 2026-12-03: "The content inside the sheet must show only above the tab
/// bar").
class _ContentAboveBar extends CustomClipper<Rect> {
  const _ContentAboveBar(this.end);

  final double end;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, end.clamp(0.0, size.height));

  @override
  bool shouldReclip(_ContentAboveBar oldClipper) => oldClipper.end != end;
}

/// HOME-LOW-STOP-TUCK: Home/Work/Add and the Plan ahead card, moved up by
/// [tuck] px and clipped at their own top (the "Where to?" bottom): only
/// the visible part takes taps; once [hidden] nothing is tappable or read.
class _Tuck extends StatelessWidget {
  const _Tuck({required this.tuck, required this.hidden, required this.child});

  final double tuck;
  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    key: const ValueKey('home-sheet-tuck-clip'),
    // Only the top edge clips (the cards' shadows keep their sides), and
    // only while tucked: MIDDLE paints exactly as before.
    clipper: const _TopEdgeOnly(),
    clipBehavior: tuck > 0 ? Clip.hardEdge : Clip.none,
    child: IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: Opacity(
          opacity: hidden ? 0 : 1,
          child: Transform.translate(offset: Offset(0, -tuck), child: child),
        ),
      ),
    ),
  );
}

class _TopEdgeOnly extends CustomClipper<Rect> {
  const _TopEdgeOnly();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, size.width * 2, size.height * 3);

  @override
  bool shouldReclip(_TopEdgeOnly oldClipper) => false;
}

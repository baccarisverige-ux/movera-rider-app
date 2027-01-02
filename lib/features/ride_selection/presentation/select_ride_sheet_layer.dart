// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: the sheet and its footer layers.
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideSheetLayer on _SelectRideState {
  /// The sheet and the fixed payment + Book footer (moved from build()).
  List<Widget> _sheetLayers(
    MediaQueryData media,
    double minSheet,
    CategoriesSplit? split,
  ) {
    return [
      _promoRowLayer(media, split),
      Positioned.fill(
        child: categoriesSplitSheet(
          split,
          media,
          const ValueKey('categories-split-sheet'),
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) => _onSheetExtent(n, media),
            // The push: at a touch the sheet is drawn a little behind the
            // finger; its lower edge is under the footer.
            child: ValueListenableBuilder<double>(
              valueListenable: _r5.hold,
              builder: (context, hold, sheet) =>
                  Transform.translate(offset: Offset(0, -hold), child: sheet),
              child: DraggableScrollableSheet(
                key: const ValueKey('select-ride-sheet'),
                controller: _sheetController,
                initialChildSize: _fractionOf(_midSheet(media), media),
                minChildSize: _fractionOf(minSheet, media),
                maxChildSize: _fractionOf(_maxSheet(media), media),
                snap: true,
                snapSizes: [_fractionOf(_midSheet(media), media)],
                snapAnimationDuration: MoveraMotion.of(
                  context,
                  selectRideSnapDuration,
                ),
                builder: (context, scroll) {
                  // CHOOSE-RIDE-REDESIGN R-5: the list's controller (the
                  // sheet's own, disposed with it) for the list top on open
                  // and the chosen ride on a switch.
                  _r5.scroll = scroll;
                  return Listener(
                    onPointerDown: _onSheetPointerDown,
                    onPointerMove: (e) =>
                        _r5.lift?.addPosition(e.timeStamp, e.position),
                    onPointerUp: _onSheetPointerUp,
                    onPointerCancel: _onSheetPointerUp,
                    child: PointerInterceptor(
                      child: Material(
                        // Plan job 10: under the promotion row the sheet has
                        // no round top and no shadow of its own (one sheet).
                        elevation: _promoBandPercent == null ? 18 : 0,
                        shadowColor: const Color(
                          0xFF162C36,
                        ).withValues(alpha: 0.16),
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(
                            _promoBandPercent == null
                                ? RiderLook.sheetRadius
                                : 0,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (n) => _onSheetScroll(n, media),
                          // New rider design (owner 2027-01-02): all white.
                          child: _sheetBody(media, scroll),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
      // The payment block and Book button stay put while the sheet moves.
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        // Owner round 3: the payment block moves the sheet too.
        child: PointerInterceptor(
          child: categoriesSplitSheet(
            split,
            media,
            const ValueKey('categories-split-footer'),
            GestureDetector(
              key: const ValueKey('select-ride-footer-drag'),
              onVerticalDragUpdate: (d) => _onHeaderDragUpdate(d, media),
              onVerticalDragEnd: (d) => _onHeaderDragEnd(d, media),
              // Fable risk: large text makes the footer taller; the stops
              // follow its measured height.
              child: _BarHeightProbe(
                onHeight: _onFooterHeight,
                child: _footer(media.padding.bottom),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  /// Owner 2026-12-22 (approved picture job-10-approved-one-sheet.png, plan
  /// job 10): the promotion row is the top of the one white sheet: a round
  /// top of 28, a green tag, "N % promotion applied" and an info sign; the
  /// sheet under it starts with a thin line and has no round top. The
  /// sheet's own height does not change; the row follows it through
  /// [_sheetSlide]. A tap (44 pt) opens the promotion's details; a drag
  /// moves the sheet as its top does.
  Widget _promoRowLayer(MediaQueryData media, CategoriesSplit? split) {
    _refitToHandleRow(media);
    final percent = _promoBandPercent;
    // A positioned nothing: a plain child would size the screen's Stack.
    if (percent == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    const rowHeight = _SelectRideState._promoRowHeight;
    const tapHeight = 44.0;
    // White under the sheet's top edge, so no seam shows between them.
    const under = 28.0;
    const green = Color(0xFF2F7A4F);
    final label = context.l10n.promotionApplied('$percent');
    final row = SizedBox(
      height: tapHeight + under,
      child: Stack(
        children: [
          Positioned(
            top: tapHeight - rowHeight,
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              key: const ValueKey('select-ride-promo-row'),
              elevation: 18,
              shadowColor: const Color(0xFF162C36).withValues(alpha: 0.16),
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(RiderLook.sheetRadius),
              ),
              clipBehavior: Clip.antiAlias,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: tapHeight,
            child: Semantics(
              button: true,
              label: label,
              onTap: _openPromotionRow,
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey('select-ride-promotion-line'),
                behavior: HitTestBehavior.opaque,
                onTap: _openPromotionRow,
                onVerticalDragUpdate: (d) => _onHeaderDragUpdate(d, media),
                onVerticalDragEnd: (d) => _onHeaderDragEnd(d, media),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    tapHeight - rowHeight + 3,
                    24,
                    0,
                  ),
                  child: Center(
                    // Large text and narrow phones: smaller, never cut.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_offer_rounded,
                            size: 16,
                            color: green,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            label,
                            key: const ValueKey('select-ride-promo-row-text'),
                            maxLines: 1,
                            style: _text(
                              15.5,
                              weight: FontWeight.w500,
                              color: green,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(width: 7),
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: RiderLook.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: AnimatedBuilder(
        animation: _sheetSlide,
        builder: (context, child) {
          final minSheet = _minSheet(media);
          final sheet =
              minSheet + (_maxSheet(media) - minSheet) * _sheetSlide.value;
          return Transform.translate(
            offset: Offset(0, media.size.height - sheet - tapHeight),
            child: child,
          );
        },
        child: categoriesSplitSheet(
          split,
          media,
          const ValueKey('categories-split-promo'),
          PointerInterceptor(child: row),
        ),
      ),
    );
  }

  /// The details of the promotion; one the app has not read yet is asked
  /// for first.
  Future<void> _openPromotionRow() async {
    final promotions = AppScope.instance.promotion;
    if (promotions.active == null) await promotions.refresh();
    final promotion = promotions.active;
    if (promotion == null || !mounted) return;
    await _openPromotionDetails(promotion);
  }

  /// A promotion that arrives late takes the grab line's row away: the low and
  /// the middle stop are that much lower, and a sheet that rests on one goes
  /// with it (the chosen car's frame stays on the footer's top).
  void _refitToHandleRow(MediaQueryData media) {
    final was = _r5.handleRow;
    final now = _r5.handleRow = _handleRow;
    final middleWas = _r5.middleWas;
    _r5.middleWas = _midSheet(media);
    if (was == null || was == now || !_sheetController.isAttached) return;
    final atLow = _sheetSlide.value < 0.01;
    final atMiddle = (_sheetController.pixels - middleWas).abs() < 1;
    if (!atLow && !atMiddle) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sheetController.isAttached) return;
      _sheetController.jumpTo(
        _fractionOf(atLow ? _minSheet(media) : _midSheet(media), media),
      );
    });
  }

  /// The handle row above the first card (no grab line under the promotion
  /// row).
  double get _handleRow => _promoBandPercent == null
      ? _SelectRideState._handleHeight
      : _SelectRideState._promoHandleHeight;

  /// Kept, not used (Rule 21): [_promoRowLayer] replaced it (owner
  /// 2026-12-22, plan job 10).
  ///
  /// Owner v38 (mockup v38, "built ready"): the black "N % promotion
  /// applied" band on the sheet top, only while a shown ride's quote
  /// carries a discount (the server sends none today, so it stays hidden;
  /// never a made-up one). Fable D: its own layer under the sheet (the
  /// sheet's height never changes for it); it follows the sheet through
  /// [_sheetSlide] with a translate, its content built once; a 44 pt tap
  /// area opens the promotion details.
  // ignore: unused_element
  Widget _promoBandLayer(MediaQueryData media, CategoriesSplit? split) {
    final percent = _promoBandPercent;
    // A positioned nothing: a plain child would size the screen's Stack.
    if (percent == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final promotion = _promotion;
    final open = promotion == null
        ? null
        : () => _openPromotionDetails(promotion);
    // CHOOSE-RIDE-REDESIGN R-5: 32 pt of band above the sheet, its lower
    // 20 pt under the sheet's 20 pt corners; the 44 pt tap area ends at the
    // sheet's top.
    const shown = _promoBandVisible;
    const under = _promoSheetRadius;
    const ink = Color(0xFFF4F4F2);
    final band = SizedBox(
      height: 44 + under,
      child: Stack(
        children: [
          // The black band.
          const Positioned(
            top: 44 - shown,
            left: 0,
            right: 0,
            height: shown + under,
            child: DecoratedBox(
              key: ValueKey('select-ride-promo-band'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF2A2A2A), Color(0xFF0D0D0D)],
                ),
              ),
            ),
          ),
          // The 44 pt tap area, above the sheet's top.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 44,
            child: Semantics(
              button: true,
              label: context.l10n.promotionApplied('$percent'),
              onTap: open,
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey('select-ride-promotion-line'),
                behavior: HitTestBehavior.opaque,
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.only(top: 44 - shown),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CustomPaint(
                          key: ValueKey('select-ride-promo-check'),
                          size: Size(12, 12),
                          painter: _PromoCheckPainter(color: ink),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            context.l10n.promotionApplied('$percent'),
                            key: const ValueKey('select-ride-promo-band-text'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _text(
                              16,
                              weight: FontWeight.w600,
                              color: ink,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 17,
                          color: ink,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: AnimatedBuilder(
        animation: _sheetSlide,
        builder: (context, child) {
          final minSheet = _minSheet(media);
          final sheet =
              minSheet + (_maxSheet(media) - minSheet) * _sheetSlide.value;
          return Transform.translate(
            offset: Offset(0, media.size.height - sheet - 44),
            child: child,
          );
        },
        // Fable 6: the band rises and falls with the sheet's split move.
        child: categoriesSplitSheet(
          split,
          media,
          const ValueKey('categories-split-promo'),
          PointerInterceptor(child: band),
        ),
      ),
    );
  }

  /// How far the promotion row shows above the sheet (0 without one).
  double get _promoBandRise =>
      _promoBandPercent == null ? 0 : _SelectRideState._promoRowHeight;

  /// The percent of the promotion row: the server's own
  /// (`appliedDiscount.percentOff`), the chosen ride's first; without one
  /// the rider's promotion's. Null (no row): no shown ride's quote carries
  /// a promotion discount.
  int? get _promoBandPercent {
    final quotes = _selection.authoritativeQuotes;
    final chosen = _selectedRideOrNull;
    for (final ride in [?chosen, ..._allRides]) {
      final quote = quotes[ride.id];
      if (quote == null) continue;
      final applied = quote.appliedDiscount;
      if (applied != null && quote.appliedOffMinor > 0) {
        if (applied.source != DiscountSource.promotion) continue;
        final percent = applied.percentOff ?? _promotion?.percentOff;
        if (percent != null) return percent;
      } else if (applied == null && quote.discountMinor > 0) {
        // A server before 0.18.213: its own discount line.
        final percent = _promotion?.percentOff;
        if (percent != null) return percent;
      }
    }
    return null;
  }
}

/// CHOOSE-RIDE-REDESIGN R-5: how far the promo band shows above the sheet
/// (32 pt: v38's 28 + 4), and the white sheet's corner radius over it.
const double _promoBandVisible = _SelectRideState._promoBandShown + 4;
const double _promoSheetRadius = 20;

/// CHOOSE-RIDE-REDESIGN R-5: the promo band's 12 pt check, a 1.8 pt
/// stroke.
class _PromoCheckPainter extends CustomPainter {
  const _PromoCheckPainter({required this.color});

  final Color color;
  final double stroke = 1.8;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.16, size.height * 0.54)
      ..lineTo(size.width * 0.41, size.height * 0.78)
      ..lineTo(size.width * 0.86, size.height * 0.26);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PromoCheckPainter oldDelegate) =>
      oldDelegate.color != color;
}

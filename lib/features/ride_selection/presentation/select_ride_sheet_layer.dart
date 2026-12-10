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
      _promoBandLayer(media, split),
      Positioned.fill(
        child: categoriesSplitSheet(
          split,
          media,
          const ValueKey('categories-split-sheet'),
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) => _onSheetExtent(n, media),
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
                  onPointerDown: (_) => _onSheetPointerDown(),
                  onPointerUp: (_) => _onSheetPointerUp(),
                  onPointerCancel: (_) => _onSheetPointerUp(),
                  child: PointerInterceptor(
                    child: Material(
                      elevation: 18,
                      shadowColor: const Color(
                        0xFF162C36,
                      ).withValues(alpha: 0.16),
                      color: Colors.white,
                      // CHOOSE-RIDE-REDESIGN R-5: over the promo band the
                      // white sheet's corners are 20 pt.
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(
                          _promoBandPercent == null ? 28 : _promoSheetRadius,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) => _onSheetScroll(n, media),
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

  /// Owner v38 (mockup v38, "built ready"): the black "N % promotion
  /// applied" band on the sheet top, only while a shown ride's quote
  /// carries a discount (the server sends none today, so it stays hidden;
  /// never a made-up one). Fable D: its own layer under the sheet (the
  /// sheet's height never changes for it); it follows the sheet through
  /// [_sheetSlide] with a translate, its content built once; a 44 pt tap
  /// area opens the promotion details.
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

  /// How far the band shows above the sheet (0 without one).
  double get _promoBandRise =>
      _promoBandPercent == null ? 0 : _promoBandVisible;

  /// The band's percent: the rider's promotion's, while a shown ride's
  /// quote carries a discount (as the quote line does, no price maths of
  /// its own); null otherwise.
  int? get _promoBandPercent {
    final quotes = _selection.authoritativeQuotes;
    final discounted = _allRides.any(
      (ride) => (quotes[ride.id]?.discountMinor ?? 0) > 0,
    );
    return discounted ? _promotion?.percentOff : null;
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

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
      _promoBandLayer(media),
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
              builder: (context, scroll) => Listener(
                onPointerDown: (_) => _onSheetPointerDown(),
                onPointerUp: (_) => _onSheetPointerUp(),
                onPointerCancel: (_) => _onSheetPointerUp(),
                child: PointerInterceptor(
                  // V38: no elevation. Material's elevation shadow is drawn
                  // as a solid grey band whenever shadows are disabled
                  // (flutter_test, some renderers). A soft gradient above
                  // the rounded top keeps the sheet's edge on the map.
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: -10,
                        height: 24,
                        child: IgnorePointer(child: _SheetEdgeShadow()),
                      ),
                      Positioned.fill(
                        child: Material(
                          color: Colors.white,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (n) => _onSheetScroll(n, media),
                            child: _sheetBody(media, scroll),
                          ),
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
  Widget _promoBandLayer(MediaQueryData media) {
    final percent = _promoBandPercent;
    // A positioned nothing: a plain child would size the screen's Stack.
    if (percent == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final promotion = _promotion;
    final open = promotion == null
        ? null
        : () => _openPromotionDetails(promotion);
    const shown = _SelectRideState._promoBandShown;
    final band = SizedBox(
      height: 44 + 10,
      child: Stack(
        children: [
          // The black band; its lower 10 pt sit behind the sheet's rounded
          // corners.
          const Positioned(
            top: 44 - shown,
            left: 0,
            right: 0,
            height: shown + 10,
            child: DecoratedBox(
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
          // The 44 pt tap area, above the sheet's top (16 of air above the
          // 28 pt the band shows).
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
                  padding: const EdgeInsets.only(top: 44 - shown + 6),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Text(
                      '\u2713 ${context.l10n.promotionApplied('$percent')} \u2304',
                      key: const ValueKey('select-ride-promo-band-text'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(
                        13,
                        weight: FontWeight.w400,
                        color: const Color(0xFFF4F4F2),
                        letterSpacing: 0.8,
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
            offset: Offset(0, media.size.height - sheet - 44),
            child: child,
          );
        },
        child: PointerInterceptor(child: band),
      ),
    );
  }

  /// How far the band shows above the sheet (0 without one).
  double get _promoBandRise =>
      _promoBandPercent == null ? 0 : _SelectRideState._promoBandShown;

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

/// The soft edge of the sheet on the map: a short fade, not a shadow, so it
/// looks the same on every renderer and never turns into a grey band.
class _SheetEdgeShadow extends StatelessWidget {
  const _SheetEdgeShadow();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF162C36).withValues(alpha: 0),
          const Color(0xFF162C36).withValues(alpha: 0.10),
        ],
      ),
    ),
  );
}

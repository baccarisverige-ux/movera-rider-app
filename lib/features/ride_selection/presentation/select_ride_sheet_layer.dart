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
                  child: Material(
                    color: Colors.white,
                    elevation: 18,
                    shadowColor: const Color(
                      0xFF162C36,
                    ).withValues(alpha: 0.16),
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
              child: _footer(media.padding.bottom),
            ),
          ),
        ),
      ),
    ];
  }
}

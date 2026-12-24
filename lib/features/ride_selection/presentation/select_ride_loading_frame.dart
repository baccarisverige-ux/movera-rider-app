part of 'select_ride.dart';

/// Fable 2026-12-15 (frame log, items 7 and 8): before the categories,
/// a full-screen "Checking your area…" page, or a plain white spinner page
/// for a saved place's fixed category, showed for a moment: a screen of
/// its own between Plan your ride and the categories. Both are now the
/// categories' own frame (the route bar, the sheet) with a small loader in
/// the sheet, and arrive with the categories' own movement.
extension _SelectRideLoadingFrame on _SelectRideState {
  Widget _loadingFrame({required Key key, Widget? below}) {
    final media = MediaQuery.of(context);
    _media = media;
    final split = CategoriesSplit.maybeOf(context);
    return Scaffold(
      key: key,
      backgroundColor: const Color(0xFFF6F5F1),
      body: Stack(
        children: [
          _topBarLayer(media, split),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _midSheet(media),
            child: categoriesSplitSheet(
              split,
              media,
              const ValueKey('categories-split-sheet'),
              Material(
                key: const ValueKey('select-ride-loading-sheet'),
                elevation: 18,
                shadowColor: const Color(0xFF162C36).withValues(alpha: 0.16),
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(RiderLook.sheetRadius),
                ),
                clipBehavior: Clip.antiAlias,
                child: DecoratedBox(
                  decoration: const BoxDecoration(gradient: _rideSky),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                    child: Column(children: [?below]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The small loader in the sheet.
  static const Widget _sheetLoader = SizedBox(
    key: ValueKey('select-ride-inline-loader'),
    width: 28,
    height: 28,
    child: CircularProgressIndicator(strokeWidth: 2.4, color: RiderLook.ink),
  );

  /// Item 7: the zones are read (first time, or again for this pickup).
  /// "Checking your area…" under the loader; a failed read says so, with
  /// Retry, in the same place.
  Widget _checkingAreaFrame() => _loadingFrame(
    key: const ValueKey('checking-area'),
    below: ListenableBuilder(
      listenable: _zones,
      builder: (context, _) {
        final l10n = context.l10n;
        final failed = _zones.failed;
        return Column(
          children: [
            if (failed)
              const Icon(
                Icons.cloud_off_outlined,
                size: 32,
                color: RiderLook.ink,
              )
            else
              _sheetLoader,
            const SizedBox(height: 16),
            Text(
              failed ? l10n.checkingYourAreaFailed : l10n.checkingYourArea,
              key: ValueKey(
                failed ? 'checking-area-failed' : 'checking-area-text',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: RiderLook.muted,
              ),
            ),
            if (failed) ...[
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('checking-area-retry'),
                style: FilledButton.styleFrom(
                  backgroundColor: RiderLook.ink,
                  shape: const StadiumBorder(),
                ),
                onPressed: _zones.retry,
                child: Text(l10n.checkingYourAreaRetry),
              ),
            ],
          ],
        );
      },
    ),
  );
}

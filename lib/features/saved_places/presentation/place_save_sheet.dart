import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/features/saved_places/application/quick_save.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// One category the rider can fix for a place (id + shown name).
typedef PlaceCategoryChoice = ({String id, String name});

/// Saved-places design S3 (owner 2026-11-18, steps 3b, 4, 4b): on the
/// categories screen opened from a recent address that is not saved, a
/// small sheet slides up as soon as the screen's open animation is done
/// (owner 2026-11-18: also on the first opening, no 2 s wait): "Spara
/// adressen?" with the address and the type chips. A type tap saves the
/// place ("Sparad som {type}" + "Ångra"), then asks for a fixed category
/// (the available categories + "Nej tack"; only on a server that knows
/// the field). The ✕, a swipe down or a tap anywhere outside the sheet
/// closes it (= ignore). It never blocks booking: nothing is shown under
/// it until it appears, and it goes away for good once closed.
///
/// Owner 2026-11-18 (phone test of #651): it slides up BY DEFAULT on top
/// of everything, whatever the car sheet's position; the screen behind is
/// dimmed 20 % (black at 0.20); with no action for [idle] after it is up
/// it closes by itself (nothing saved). A chip tap stops that timer; after "Sparad som
/// ..." the category question closes the same way after [idle].
class PlaceSaveSheet extends StatefulWidget {
  const PlaceSaveSheet({
    super.key,
    required this.address,
    required this.categories,
    this.quickSave,
    this.delay = Duration.zero,
    this.idle = const Duration(seconds: 5),
  });

  /// The black dim over the screen behind the sheet (owner: 20 %).
  static const double dimOpacity = 0.20;

  final String address;

  /// The categories available here now (read when the question shows).
  final List<PlaceCategoryChoice> Function() categories;
  final PlaceQuickSave? quickSave;

  /// Extra wait after the screen's open animation (none by default).
  final Duration delay;

  /// Tests: an extra wait for every sheet (to move the car sheet first).
  @visibleForTesting
  static Duration? debugExtraDelay;

  /// No action for this long closes the sheet (nothing saved).
  final Duration idle;

  @override
  State<PlaceSaveSheet> createState() => _PlaceSaveSheetState();
}

class _PlaceSaveSheetState extends State<PlaceSaveSheet>
    with SingleTickerProviderStateMixin {
  static const _ink = RiderLook.ink;
  static const _muted = RiderPlain.words;
  static const _green = Color(0xFF117C4B);

  late final PlaceQuickSave _save = widget.quickSave ?? PlaceQuickSave();
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  Timer? _timer;
  Timer? _idle;
  bool _closed = false;
  String? _savedType;
  Object? _before;

  /// The route's open animation this sheet waits for (null once shown).
  Animation<double>? _routeOpen;
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown || _routeOpen != null) return;
    final open = ModalRoute.of(context)?.animation;
    if (open == null || open.isCompleted) {
      _scheduleShow();
    } else {
      _routeOpen = open..addStatusListener(_onRouteOpen);
    }
  }

  void _onRouteOpen(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _routeOpen?.removeStatusListener(_onRouteOpen);
    _routeOpen = null;
    _scheduleShow();
  }

  /// Owner 2026-11-18: it comes up as soon as the categories screen's
  /// two-part open has finished (no 2 s wait), the first opening included.
  void _scheduleShow() {
    final extra = PlaceSaveSheet.debugExtraDelay ?? widget.delay;
    if (extra == Duration.zero) {
      _show();
    } else {
      _timer = Timer(extra, _show);
    }
  }

  /// The 5 s idle close starts only once the sheet is fully up (frame
  /// driven): a slow first frame (the web map loading on the first
  /// opening) can no longer run the clock out before it was ever seen.
  void _show() {
    if (!mounted || _closed || _shown) return;
    _shown = true;
    _slide.forward().then((_) {
      if (mounted && !_closed && _savedType == null) _startIdle();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _idle?.cancel();
    _routeOpen?.removeStatusListener(_onRouteOpen);
    _slide.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closed) return;
    _timer?.cancel();
    _idle?.cancel();
    await _slide.reverse();
    if (mounted) setState(() => _closed = true);
  }

  /// Owner: 5 s with no action closes the sheet; any action restarts it
  /// or (a chip tap) stops it.
  void _startIdle() {
    _idle?.cancel();
    _idle = Timer(widget.idle, () {
      if (mounted) unawaited(_close());
    });
  }

  Future<void> _pickType(String type) async {
    _idle?.cancel();
    final Object before;
    try {
      before = await _save.save(widget.address, type);
    } catch (_) {
      // The save failed: nothing was saved and the question stays as it
      // was, so the 5 s idle close starts again (it never stays open).
      if (mounted && !_closed) _startIdle();
      return;
    }
    if (!mounted) return;
    setState(() {
      _savedType = type;
      _before = before;
    });
    // "Sparad som ..." (with the category question, or on an older server
    // only the undo) closes by itself after [idle] with no action.
    _startIdle();
  }

  Future<void> _undo() async {
    _idle?.cancel();
    final before = _before;
    if (before != null) await _save.undo(before);
    if (mounted) unawaited(_close());
  }

  Future<void> _fix(String categoryId) async {
    _idle?.cancel();
    final type = _savedType;
    if (type != null) {
      await _save.fixCategory(widget.address, type, categoryId);
    }
    if (mounted) unawaited(_close());
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, child) {
        if (_slide.isDismissed) return const SizedBox.shrink();
        // Over the web map the taps must reach Flutter, not the map.
        return PointerInterceptor(
          child: Stack(
            children: [
              // Step 4b: a tap anywhere outside the sheet closes it; the
              // screen behind is dimmed 20 % (owner 2026-11-18).
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('place-save-outside'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: ColoredBox(
                    key: const ValueKey('place-save-dim'),
                    color: Colors.black.withValues(
                      alpha: PlaceSaveSheet.dimOpacity * _slide.value,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: FractionalTranslation(
                  translation: Offset(
                    0,
                    1 - Curves.easeOutCubic.transform(_slide.value),
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        );
      },
      child: GestureDetector(
        key: const ValueKey('place-save-sheet'),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 100) unawaited(_close());
        },
        onTap: () {}, // a tap inside is not "outside"
        child: Material(
          color: Colors.white,
          elevation: 20,
          shadowColor: const Color(0x33162C36),
          borderRadius: RiderPlain.top,
          child: RiderSheetGround(
            radius: 26,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const RiderSheetLine(below: 6),
                    if (_savedType == null)
                      ..._ask(context)
                    else
                      ..._saved(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _closeButton(BuildContext context) => IconButton(
    key: const ValueKey('place-save-close'),
    tooltip: context.l10n.close,
    onPressed: _close,
    icon: const Icon(Icons.close_rounded, size: 20, color: _ink),
  );

  List<Widget> _ask(BuildContext context) => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 12, right: 8),
          child: Icon(Icons.bookmark_add_outlined, size: 20, color: _ink),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.placesSaveAddress,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
              ],
            ),
          ),
        ),
        _closeButton(context),
      ],
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in PlaceQuickSave.types)
          _chip(
            key: ValueKey('place-save-type-$type'),
            drawing: _typeDrawing(type),
            label: PlaceQuickSave.label(type),
            onTap: () => _pickType(type),
          ),
      ],
    ),
  ];

  List<Widget> _saved(BuildContext context) {
    final ask = _save.categorySupported ? widget.categories() : const [];
    return [
      Row(
        children: [
          RiderSmallDrawing(RiderPlainDrawing.done.asset, size: 23, room: 18),
          const SizedBox(width: 6),
          Flexible(
            fit: FlexFit.loose,
            flex: 3,
            child: Text(
              context.l10n.placesSavedAs(PlaceQuickSave.label(_savedType!)),
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: _green,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              strutStyle: const StrutStyle(fontSize: 14.5),
            ),
          ),
          TextButton(
            key: const ValueKey('place-save-undo'),
            onPressed: _undo,
            child: Text(
              context.l10n.placesUndo,
              style: const TextStyle(
                color: _ink,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const Spacer(flex: 1),
          _closeButton(context),
        ],
      ),
      if (ask.isNotEmpty) ...[
        Text(
          context.l10n.placesAskFixCategory,
          style: const TextStyle(fontSize: 13.5, color: _ink),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in ask)
              _chip(
                key: ValueKey('place-save-category-${c.id}'),
                label: c.name,
                onTap: () => _fix(c.id),
              ),
            TextButton(
              key: const ValueKey('place-save-no-thanks'),
              onPressed: _close,
              child: Text(
                context.l10n.placesNoThanks,
                style: const TextStyle(color: _muted),
              ),
            ),
          ],
        ),
      ],
    ];
  }

  Widget _chip({
    required Key key,
    String? drawing,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      key: key,
      color: RiderLook.card,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (drawing != null) ...[
                RiderSmallDrawing(drawing, size: 21, room: 16),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The drawing on the chip of a place type.
String _typeDrawing(String type) => switch (type) {
  'home' => RiderSticker.home.asset,
  'work' => RiderSticker.work.asset,
  'school' => RiderSticker.school.asset,
  'gym' => RiderSticker.gym.asset,
  'family' => RiderSticker.people.asset,
  _ => RiderSticker.pin.asset,
};

/// The icon of a place type, the same as Home's saved places row (Hem a
/// house, Jobb a work bag, custom types their own).
IconData placeTypeIcon(String type) => switch (type) {
  'home' => Icons.home_outlined,
  'work' || 'office' => Icons.work_outline,
  'gym' => Icons.fitness_center_rounded,
  'mall' => Icons.local_mall_outlined,
  'school' => Icons.school_outlined,
  'airport' => Icons.flight_takeoff_rounded,
  'family' => Icons.family_restroom_rounded,
  'restaurant' => Icons.restaurant_rounded,
  _ => Icons.place_outlined,
};

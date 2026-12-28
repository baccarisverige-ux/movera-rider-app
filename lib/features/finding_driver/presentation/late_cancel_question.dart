import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// Decisions 243 and 244 (owner 2026-12-23,
/// late-cancel-question-2026-12-23.png): the small question behind the plain
/// word Cancel of a long search. Nothing is sent before the white button with
/// the red text; the black button, a tap beside it and a swipe down go back to
/// the search. The X at the top keeps its sheet with the reasons.
///
/// Decision 246 (late-cancel-question-2-2026-12-23.png): [offer] is the
/// upgrade the big cancel sheet shows, as one light grey line; it may come
/// while the question is open and goes when it runs out. [onSwitch] runs once
/// the question is closed.
///
/// [note] is shown instead of "Cancelling is free now". True once [commit]
/// said the ride is cancelled.
Future<bool> showLateCancelQuestion(
  BuildContext context, {
  required String note,
  required Future<bool> Function() commit,
  ValueListenable<bool>? driverMatched,
  ValueListenable<UpgradeQuote?>? offer,
  String Function(String categoryId)? categoryName,
  VoidCallback? onSwitch,
}) async {
  SheetCoordinator.instance.open(RideSheet.cancel);
  final committed = await MoveraSheet.show<bool>(
    context: context,
    barrierColor: const Color(0x6B000000),
    radius: CancelSheetLook.sheetRadius,
    builder: (_) => RiderSheetGround(
      radius: 0,
      child: LateCancelQuestion(
        note: note,
        commit: commit,
        driverMatched: driverMatched,
        offer: offer,
        categoryName: categoryName,
        onSwitch: onSwitch,
      ),
    ),
  );
  SheetCoordinator.instance.close(RideSheet.cancel);
  return committed == true;
}

class LateCancelQuestion extends StatefulWidget {
  const LateCancelQuestion({
    super.key,
    required this.note,
    required this.commit,
    this.driverMatched,
    this.offer,
    this.categoryName,
    this.onSwitch,
  });

  final String note;
  final Future<bool> Function() commit;

  /// Closes the question once it turns true, unless the cancel is on its way.
  final ValueListenable<bool>? driverMatched;

  /// The upgrade to show, all amounts from the server; null: no line.
  final ValueListenable<UpgradeQuote?>? offer;
  final String Function(String categoryId)? categoryName;
  final VoidCallback? onSwitch;

  @override
  State<LateCancelQuestion> createState() => _LateCancelQuestionState();
}

class _LateCancelQuestionState extends State<LateCancelQuestion> {
  static const _red = Color(0xFFD92D20);

  bool _busy = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.driverMatched?.addListener(_onDriverMatched);
    if (widget.driverMatched?.value == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onDriverMatched());
    }
  }

  @override
  void dispose() {
    widget.driverMatched?.removeListener(_onDriverMatched);
    super.dispose();
  }

  void _onDriverMatched() {
    if (widget.driverMatched?.value == true && !_busy) _close(false);
  }

  /// False: a swipe or a tap beside it is closing it already.
  bool _close(bool result) {
    if (_closed || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isActive) return false;
    _closed = true;
    // L-RIDER-CANCEL-POP: only this question, never a page on top of it.
    if (route == null || route.isCurrent) {
      Navigator.pop(context, result);
    } else {
      Navigator.removeRoute<Object?>(context, route, result);
    }
    return true;
  }

  Future<void> _cancel() async {
    if (_busy || _closed) return;
    setState(() => _busy = true);
    var committed = false;
    try {
      committed = await widget.commit();
    } finally {
      _close(committed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inset = MediaQuery.paddingOf(context).bottom;
    final label = moveraFont(fontSize: 16.5, fontWeight: FontWeight.w600);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return SingleChildScrollView(
      key: const ValueKey('late-cancel-question'),
      padding: EdgeInsets.fromLTRB(20, 12, 20, inset > 0 ? inset : 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFDEDEE2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Text(
            l10n.lateCancelTitle,
            textAlign: TextAlign.center,
            style: moveraFont(
              fontSize: 22,
              height: 28 / 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: const Color(0xFF111111),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.note,
            key: const ValueKey('late-cancel-note'),
            textAlign: TextAlign.center,
            style: moveraFont(
              fontSize: 15.5,
              height: 22 / 15.5,
              color: const Color(0xFF6A6A70),
            ),
          ),
          if (widget.offer case final offer?)
            LateCancelOffer(
              offer: offer,
              categoryName: widget.categoryName ?? (id) => id,
              onSwitch: _busy
                  ? null
                  : () {
                      if (_close(false)) widget.onSwitch?.call();
                    },
            )
          else
            const SizedBox(height: 28),
          ButtonMinHeight(
            height: 56,
            child: FilledButton(
              key: const ValueKey('late-cancel-keep'),
              onPressed: _busy ? null : () => _close(false),
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                shape: shape,
              ),
              child: Text(
                l10n.keepSearching,
                textAlign: TextAlign.center,
                style: label.copyWith(color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ButtonMinHeight(
            height: 56,
            child: OutlinedButton(
              key: const ValueKey('late-cancel-yes'),
              onPressed: _busy ? null : _cancel,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                disabledBackgroundColor: Colors.white,
                foregroundColor: _red,
                side: const BorderSide(color: Color(0xFFE7E7EA), width: 1.5),
                shape: shape,
              ),
              child: Text(
                _busy ? l10n.cancelling : l10n.cancelRide,
                textAlign: TextAlign.center,
                style: label.copyWith(color: _red),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The upgrade line of the question and the space around it. It goes by
/// itself once the price ran out or the rider is blocked; no countdown.
class LateCancelOffer extends StatefulWidget {
  const LateCancelOffer({
    super.key,
    required this.offer,
    required this.categoryName,
    required this.onSwitch,
  });

  final ValueListenable<UpgradeQuote?> offer;
  final String Function(String categoryId) categoryName;
  final VoidCallback? onSwitch;

  @override
  State<LateCancelOffer> createState() => _LateCancelOfferState();
}

class _LateCancelOfferState extends State<LateCancelOffer> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.offer, RiderModeration.current]),
    builder: (context, _) {
      final quote = widget.offer.value;
      if (quote == null ||
          quote.isRaise ||
          RiderModeration.noRideChanges ||
          quote.secondsLeft(DateTime.now()) == 0) {
        return const SizedBox(height: 28);
      }
      final l10n = context.l10n;
      final small = moveraFont(
        fontSize: 13.5,
        height: 18 / 13.5,
        color: const Color(0xFF6A6A70),
      );
      final line = Container(
        key: const ValueKey('late-cancel-offer'),
        padding: const EdgeInsets.fromLTRB(16, 8, 14, 8),
        constraints: const BoxConstraints(minHeight: 88),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F6F8),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const CustomPaint(size: Size(22, 22), painter: _Flash()),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.scUpgradeConfirmButton(
                      widget.categoryName(quote.toCategoryId!),
                    ),
                    style: moveraFont(
                      fontSize: 16,
                      height: 21 / 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF111111),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.lateCancelFaster('+${formatMoney(quote.difference!)}'),
                    style: small,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    l10n.scTakingLongNewPriceNoEta(formatMoney(quote.fare!)),
                    style: small,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 38 high to see, 48 to touch.
            OutlinedButton(
              key: const ValueKey('late-cancel-switch'),
              onPressed: widget.onSwitch,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF111111),
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 17),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
                side: const BorderSide(color: Color(0xFFE3E3E7), width: 1.5),
                shape: const StadiumBorder(),
              ),
              child: Text(
                l10n.scUpgradeSwitch,
                style: moveraFont(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF111111),
                ),
              ),
            ),
          ],
        ),
      );
      return Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 20),
        child: line,
      );
    },
  );
}

/// The blue flash of the approved picture.
class _Flash extends CustomPainter {
  const _Flash();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final path = Path()
      ..moveTo(13.5, 2)
      ..lineTo(4.5, 13.5)
      ..relativeLineTo(6, 0)
      ..lineTo(9.5, 22)
      ..relativeLineTo(9.5, -12)
      ..relativeLineTo(-6.2, 0)
      ..close();
    final paint = Paint()..color = const Color(0xFF2F6BF6);
    canvas
      ..drawPath(path, paint)
      ..drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_Flash old) => false;
}

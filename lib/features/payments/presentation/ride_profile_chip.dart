import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-6 (owner pictures Bs, 6a, 6b, 2026-12-15): the
/// "Personal ⌄" / "Business ⌄" chip at the right of a pay row. It only
/// SHOWS the rider's current profile ([RideProfileChoice], read only); a
/// tap does what a tap on the row does (the row's own action).
///
/// Shown only while the Business profile is switched on
/// (`flags.businessProfile`). [reload] makes it read the profile again,
/// e.g. after the rider comes back from the payment page.
class RideProfileChip extends StatefulWidget {
  const RideProfileChip({
    super.key,
    this.onTap,
    this.reload,
    this.compact = false,
    this.dense = false,
  });

  final VoidCallback? onTap;
  final Listenable? reload;

  /// A narrow phone: the icon and the arrow only (the colour and the icon
  /// still show the profile; a screen reader says its name).
  final bool compact;

  /// Payment screens D-7 (owner picture 6a / 6f): the chip at the picture's
  /// size on Choose a ride, about 25 pt tall with a thin outline; the same
  /// icon, word, arrow, colours and semantics. Its tap target stays at least
  /// [denseTapHeight] tall (taps just outside the outline count). Off (the
  /// default), the chip is exactly as before.
  final bool dense;

  /// The smallest tap target of the dense chip.
  static const double denseTapHeight = 44;

  /// Personal grey, Business light blue, no line (rider look, 2026-12-24).
  static const Color businessFill = RiderLook.blueFill;
  static const Color businessInk = RiderLook.blueText;
  static const Color personalInk = RiderLook.ink;

  /// Whether the chip shows at all (the flag; tests switch it).
  static bool Function() enabled = _flagOn;

  static bool _flagOn() => AppScope.instance.flags.businessProfile;

  /// The saved profile (tests answer without a phone store).
  @visibleForTesting
  static Future<bool> Function() loadBusiness = RideProfileChoice.load;

  @override
  State<RideProfileChip> createState() => _RideProfileChipState();
}

class _RideProfileChipState extends State<RideProfileChip> {
  bool _business = false;
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    widget.reload?.addListener(_read);
    _read();
  }

  @override
  void didUpdateWidget(RideProfileChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reload != widget.reload) {
      oldWidget.reload?.removeListener(_read);
      widget.reload?.addListener(_read);
    }
  }

  @override
  void dispose() {
    widget.reload?.removeListener(_read);
    super.dispose();
  }

  void _read() {
    final read = ++_reads;
    unawaited(
      RideProfileChip.loadBusiness().then((business) {
        // Only the newest read counts; an older, slower one is dropped.
        if (!mounted || read != _reads || business == _business) return;
        setState(() => _business = business);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final business = _business;
    final ink = business
        ? RideProfileChip.businessInk
        : RideProfileChip.personalInk;
    final label = business
        ? l10n.rideProfileBusiness
        : l10n.rideProfilePersonal;
    final dense = widget.dense;
    final chip = Material(
      key: ValueKey(
        business ? 'ride-profile-chip-business' : 'ride-profile-chip-personal',
      ),
      color: business ? RideProfileChip.businessFill : RiderLook.card,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: widget.onTap,
        child: ConstrainedBox(
          // The whole pay row around it is the larger tap target.
          constraints: BoxConstraints(minHeight: dense ? 25 : 36),
          child: Padding(
            padding: dense
                ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (business)
                  Icon(
                    Icons.business_center_rounded,
                    size: dense ? 15 : 17,
                    color: ink,
                  )
                else
                  // The sticker keeps the old icon's room and is drawn larger.
                  SizedBox.square(
                    dimension: dense ? 15 : 17,
                    child: const OverflowBox(
                      maxWidth: 21,
                      maxHeight: 21,
                      child: RiderStickerIcon(RiderSticker.person, size: 21),
                    ),
                  ),
                if (!widget.compact) ...[
                  SizedBox(width: dense ? 5 : 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.roboto(
                        fontSize: dense ? 13 : 14.5,
                        fontWeight: FontWeight.w600,
                        color: ink,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: dense ? 15 : 18,
                  color: ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: dense
          // A tap just above or below the thin chip still counts: the
          // target is at least [RideProfileChip.denseTapHeight] tall.
          ? GestureDetector(
              key: const ValueKey('ride-profile-chip-tap-area'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: RideProfileChip.denseTapHeight,
                ),
                child: Center(widthFactor: 1, child: chip),
              ),
            )
          : chip,
    );
  }
}

/// The rider's profile as a plain word, only to read (owner 2026-12-23,
/// decisions 232 and 237: Set pickup). No tap, no arrow, no frame.
class RideProfileWord extends StatefulWidget {
  const RideProfileWord({super.key, required this.style});

  final TextStyle style;

  @override
  State<RideProfileWord> createState() => _RideProfileWordState();
}

class _RideProfileWordState extends State<RideProfileWord> {
  late final Future<bool> _business = RideProfileChip.loadBusiness();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _business,
    builder: (context, read) => Text(
      read.data ?? false
          ? context.l10n.rideProfileBusiness
          : context.l10n.rideProfilePersonal,
      textAlign: TextAlign.right,
      style: widget.style,
    ),
  );
}

import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:movera_rider/core/web/map_touch.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart'
    show pickupSpotStreet;
import 'package:movera_rider/features/pickup/presentation/set_pickup_drawings.dart'
    show SetPickupLabel;
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart'
    show PickupPin, pickupPinDrop, pickupPinLift, pickupPinTipOffset;
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_map_marks.dart';
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';

/// Owner 2026-11-23 (pe-C-a / pe-C-b): the compact bottom card of the
/// pickup edit mode while searching.
class PickupEditCard extends StatelessWidget {
  const PickupEditCard({
    super.key,
    required this.address,
    required this.onSearch,
    required this.onConfirm,
    this.oldPrice,
    this.newPrice,
    this.currency = 'SEK',
    this.busy = false,
    this.cardHold,
  });

  /// Fable research M1 (contract.json#cardPayments.holdShown): the EXTRA
  /// card hold of this move (`RouteQuote.cardHold`), shown above Confirm;
  /// the caller passes none for a cash ride.
  final Money? cardHold;

  final String address;
  final VoidCallback onSearch;
  final VoidCallback? onConfirm;

  /// Both set when the pin is beyond the free zone and priced.
  final double? oldPrice;
  final double? newPrice;
  final String currency;
  final bool busy;

  bool get _priced => oldPrice != null && newPrice != null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('pickup-edit-card'),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(MoveraTokens.radiusSheet),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F162C36),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: MoveraTokens.line,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.liveAdjustPickupButton,
              style: moveraFont(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: MoveraTokens.ink,
              ),
            ),
            Text(
              l10n.fdAdjustSubtitle,
              style: moveraFont(fontSize: 13, color: MoveraTokens.muted),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: MoveraTokens.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Container(
                    height: 48,
                    padding: const EdgeInsets.only(left: 14),
                    decoration: BoxDecoration(
                      color: RiderLook.card,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const AppIconAsset(
                          AppAssets.solarMapPoint,
                          size: 20,
                          color: RiderLook.ink,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            address,
                            key: const ValueKey('pickup-edit-address'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: moveraFont(
                              fontSize: 15,
                              color: MoveraTokens.ink,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('pickup-edit-search'),
                          tooltip: l10n.fdSearchAddress,
                          onPressed: onSearch,
                          icon: const AppIconAsset(
                            AppAssets.solarSearch,
                            size: 20,
                            color: MoveraTokens.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_priced) ...[
                    const SizedBox(height: 8),
                    Text.rich(
                      key: const ValueKey('pickup-edit-price-line'),
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatMajor(oldPrice!, currency),
                            style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: MoveraTokens.muted,
                            ),
                          ),
                          TextSpan(text: ' ${l10n.newPrice} '),
                          TextSpan(
                            text: formatMajor(newPrice!, currency),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: RiderLook.ink,
                            ),
                          ),
                        ],
                      ),
                      style: moveraFont(fontSize: 14, color: MoveraTokens.ink),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (cardHold case final hold?)
                    CardHoldNotice(
                      hold: hold,
                      textAlign: TextAlign.center,
                      style: moveraFont(
                        fontSize: 12.5,
                        color: MoveraTokens.muted,
                      ),
                    ),
                  ButtonMinHeight(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      key: const ValueKey('pickup-edit-confirm'),
                      style: FilledButton.styleFrom(
                        backgroundColor: SearchingMarkColors.pill,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        textStyle: moveraFont(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: busy ? null : onConfirm,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _priced
                                  ? l10n.confirmNewPrice
                                  : l10n.confirmPickup,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The pin of the edit mode: the very pin and label of "Set your pickup
/// spot" (owner 2026-12-23), with the same lift and drop, and beyond the free
/// zone the "+N kr" bubble beside it.
class PickupEditPin extends StatefulWidget {
  const PickupEditPin({
    super.key,
    required this.tipY,
    required this.place,
    required this.moving,
    this.extra,
  });

  /// Where the tip stands, from the top of the screen: on the saved point.
  final double tipY;

  /// The address under the tip; null while it is not known yet.
  final String? place;

  /// The map moves under the pin.
  final bool moving;

  /// "+16 kr", beyond the zone once priced.
  final String? extra;

  @override
  State<PickupEditPin> createState() => _PickupEditPinState();
}

class _PickupEditPinState extends State<PickupEditPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lift = pickupPinLift(this);
  late final CurvedAnimation _drop = pickupPinDrop(_lift);
  MapTouchSubscription? _touch;
  bool _finger = false;

  @override
  void initState() {
    super.initState();
    // As on Set pickup: on the web the pin follows the finger, never the
    // sliding map (the phone's browser would run out of graphics memory).
    _touch = watchMapTouch(
      onDown: () {
        _finger = true;
        _lift.forward();
      },
      onUp: () {
        _finger = false;
        if (!widget.moving) _lift.reverse();
      },
    );
  }

  @override
  void didUpdateWidget(PickupEditPin old) {
    super.didUpdateWidget(old);
    if (old.moving == widget.moving) return;
    if (!widget.moving) {
      if (!_finger) _lift.reverse();
    } else if (!kIsWeb) {
      _lift.forward();
    }
  }

  @override
  void dispose() {
    _touch?.cancel();
    _drop.dispose();
    _lift.dispose();
    super.dispose();
  }

  String? get _street {
    final place = widget.place;
    if (widget.moving ||
        needsDroppedPinLabel(place) ||
        isDroppedPinLabel(place)) {
      return null;
    }
    return pickupSpotStreet(L10n.place(place!));
  }

  @override
  Widget build(BuildContext context) {
    final top = widget.tipY - pickupPinTipOffset;
    final extra = widget.extra;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned(
              top: top,
              left: 0,
              right: 0,
              child: Center(
                child: PickupPin(
                  key: const ValueKey('pickup-edit-pin'),
                  lift: _drop,
                  color: Colors.black,
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: box.maxHeight - top + SetPickupLabel.overPin,
              child: AnimatedBuilder(
                animation: _lift,
                builder: (context, _) {
                  final street = _street;
                  if (street == null || !_lift.isDismissed) {
                    return const SizedBox.shrink();
                  }
                  return Center(
                    child: SetPickupLabel(
                      key: const ValueKey('pickup-edit-bubble'),
                      text: context.l10n.pickupLabelAt(street),
                      style: SetPickupLabel.words,
                    ),
                  );
                },
              ),
            ),
            if (extra != null)
              Positioned(
                top: top + 3,
                left: box.maxWidth / 2 + 24,
                child: Container(
                  key: const ValueKey('pickup-edit-extra'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: RiderLook.ink,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    extra,
                    style: moveraFont(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

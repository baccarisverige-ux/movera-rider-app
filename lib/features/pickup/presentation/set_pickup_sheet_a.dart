part of 'set_pickup_page.dart';

// Owner 2026-12-12: the confirm sheet as mockup Option A (the clean list),
// on [SetPickupPage.optionA]. Sheet down: the ride row, the pickup row and
// Confirm; sheet up adds the pickup spots, bags and payment. The sheet as
// it was stays in set_pickup_sheet.dart (Rule 21).

/// Option A's one calm palette: ink, one grey, hairlines, one accent.
const Color _aInk = Color(0xFF111111);
const Color _aGrey = Color(0xFF6E6E73);
const Color _aHair = Color(0xFFECECEE);
const Color _aWash = Color(0xFFF5F5F7);
const Color _aAccent = Color(0xFF1A4FD6);
const Color _aPickup = Color(0xFF079A60);
const Color _aPickupRing = Color(0xFFDCEFE6);

/// The icon column of the rows (the texts start after it, all aligned).
const double _aIconColumn = 28;
const double _aIconGap = 14;

extension _SetPickupSheetA on _SetPickupPageState {
  /// Two weights only: regular and semibold.
  TextStyle _a(double size, {bool strong = false, Color color = _aInk}) =>
      GoogleFonts.roboto(
        fontSize: size,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: color,
        height: 1.25,
      );

  List<Widget> _sheetListA() => [
    _rideRowA(),
    _hairlineA(),
    _pickupRowA(),
    _reveal(0.15, 0.75, _spotChipsA()),
    _reveal(0.25, 0.85, _hairlineA(indent: _aIconColumn + _aIconGap)),
    _reveal(0.25, 0.85, _bagsRowA()),
    _reveal(0.4, 1.0, _hairlineA(indent: _aIconColumn + _aIconGap)),
    _reveal(0.4, 1.0, _payRowA()),
  ];

  Widget _hairlineA({double indent = 0}) => Container(
    height: 1,
    margin: EdgeInsets.only(left: indent),
    color: _aHair,
  );

  /// The chosen category: its car picture (as on the category list), the
  /// name with the blue seats, the times, and the price at the end. A tap
  /// goes back to the categories when that is allowed.
  Widget _rideRowA() {
    final ride = widget.ride;
    final id = ride.rideId ?? ride.name.trim().toLowerCase();
    final fare = _fare;
    final times = _timesLine;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          RidePicture(
            key: const ValueKey('set-pickup-ride-picture'),
            rideId: id,
            imageKey: ride.image,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        rideNameFor(ride.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _a(17, strong: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      label: context.l10n.rideSeatsSpoken(ride.seats),
                      excludeSemantics: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            key: ValueKey('set-pickup-seats-person'),
                            size: 15,
                            color: _aAccent,
                          ),
                          const SizedBox(width: 1),
                          Text('${ride.seats}', style: _a(13)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (times.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    times,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _a(13, color: _aGrey),
                  ),
                ],
                // PROMOTIONS price (0.18.213): the discount is named; the
                // full price is struck through beside the price.
                if (fare.discountKr > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    fare.promotionPercent == null
                        ? context.l10n.promotion
                        : context.l10n.promotionPercent(
                            '${fare.promotionPercent}',
                          ),
                    key: const ValueKey('set-pickup-promotion'),
                    style: _a(12.5, color: _aAccent),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fare.format(fare.totalKr),
                key: const ValueKey('set-pickup-price'),
                style: _a(17, strong: true),
              ),
              if (fare.discountKr > 0)
                Text(
                  fare.format(fare.totalKr + fare.discountKr),
                  key: const ValueKey('set-pickup-price-before'),
                  style: _a(12.5, color: _aGrey).copyWith(
                    decoration: TextDecoration.lineThrough,
                    decorationColor: _aGrey,
                  ),
                ),
              if (_requoting)
                Text(
                  context.l10n.updatingPrice,
                  key: const ValueKey('set-pickup-requoting'),
                  style: _a(12, color: _aGrey),
                ),
            ],
          ),
        ],
      ),
    );
    if (!widget.showChangeCategory) return row;
    return Semantics(
      button: true,
      label: context.l10n.placesChangeCategory,
      child: InkWell(
        key: const ValueKey('set-pickup-change-category'),
        onTap: () {
          if (!_held) Navigator.pop(context);
        },
        child: row,
      ),
    );
  }

  Widget _pickupDotA() => Container(
    width: 18,
    height: 18,
    decoration: const BoxDecoration(
      color: _aPickupRing,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Container(
      width: 10,
      height: 10,
      decoration: const BoxDecoration(color: _aPickup, shape: BoxShape.circle),
    ),
  );

  /// One list row: the icon column, the texts, what sits at the end.
  Widget _rowA({
    required Widget leading,
    required Widget title,
    Widget? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    Key? key,
  }) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: _aIconColumn,
            child: Center(child: leading),
          ),
          const SizedBox(width: _aIconGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, ?subtitle],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (onTap == null) return KeyedSubtree(key: key, child: row);
    return InkWell(key: key, onTap: onTap, child: row);
  }

  /// The pickup: the dot, the address, the spot (or where the pin is) on
  /// a grey line under it (sheet up), and "Change".
  Widget _pickupRowA() {
    final spot = _selectedSpot;
    final subtitle = _resolving
        ? context.l10n.findingTheAddress
        : spot != null
        ? spot.title
        : _atCurrentLocation
        ? context.l10n.yourCurrentLocation
        : context.l10n.dragMapToAdjust;
    return _rowA(
      key: const ValueKey('set-pickup-address-row'),
      onTap: _searchAddress,
      leading: _pickupDotA(),
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Text(
          // B3 (finder 2026-11-07): "Pickup location" in the app language.
          L10n.place(_address),
          key: ValueKey(_address),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _a(15.5),
        ),
      ),
      subtitle: _reveal(
        0.0,
        0.5,
        Container(
          width: double.infinity,
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _a(13, color: _aGrey),
          ),
        ),
      ),
      trailing: Text(context.l10n.change, style: _a(14.5, color: _aAccent)),
    );
  }

  /// The pickup spots of the address (Main entrance, …) and "On map", as
  /// quiet chips under the pickup row; the chosen one is ink.
  Widget _spotChipsA() {
    Widget chip(
      String label,
      VoidCallback onTap, {
      IconData? icon,
      bool selected = false,
      Key? key,
    }) {
      final fg = selected ? Colors.white : _aInk;
      return Padding(
        key: key,
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: selected ? _aInk : _aWash,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: fg),
                    const SizedBox(width: 5),
                  ],
                  Text(label, style: _a(13, color: fg)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(
        left: _aIconColumn + _aIconGap,
        bottom: 12,
      ),
      child: SingleChildScrollView(
        key: const ValueKey('set-pickup-spots'),
        // The chips start at the texts' edge, not centred.
        clipBehavior: Clip.none,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final spot in _spots)
              Semantics(
                button: true,
                selected: _selectedSpot?.id == spot.id,
                label: '${spot.title}, ${spot.subtitle}',
                child: chip(
                  spot.title,
                  () => _useSpot(spot),
                  icon: _SetPickupPageState._spotIcon(spot.kind),
                  selected: _selectedSpot?.id == spot.id,
                  key: ValueKey('set-pickup-spot-${spot.id}'),
                ),
              ),
            chip(
              context.l10n.onMap,
              () => _settleSheet(false),
              icon: Icons.add_rounded,
            ),
          ],
        ),
      ),
    );
  }

  /// Bags: a small segmented control; the choice is a white pill.
  Widget _bagsRowA() {
    final labels = _bagLabels;
    return _rowA(
      key: const ValueKey('set-pickup-bags-row'),
      leading: const Icon(Icons.luggage_outlined, size: 21, color: _aInk),
      title: Text(context.l10n.notesBags, style: _a(15.5)),
      trailing: Container(
        key: const ValueKey('set-pickup-bags-track'),
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: _aWash,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++)
              Semantics(
                selected: _bags == i,
                button: true,
                label: context.l10n.bagsLabel(labels[i]),
                excludeSemantics: true,
                child: GestureDetector(
                  key: ValueKey('set-pickup-bags-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    // ignore: invalid_use_of_protected_member
                    setState(() => _bags = i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minWidth: 46),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: _bags == i ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: _bags == i
                          ? const [
                              BoxShadow(
                                color: Color(0x1F000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(labels[i], style: _a(13.5, strong: _bags == i)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Payment: the method's icon (Pay in car: the owner's receipt and card),
  /// its name, the wallet part when the wallet pays some, and a chevron.
  Widget _payRowA() {
    final fare = _fare;
    final split = fare.split;
    final name = paymentNameFor(_payment.brand, _payment.name);
    final detail = split.usesWallet
        ? '${context.l10n.moveraWallet} -${split.walletLabel} · '
              '${split.paidByWallet ? context.l10n.nothingMoreToPay : split.remainderLabel}'
        : _payment.brand == 'cash'
        ? ''
        : paymentDetailFor(_payment.brand, _payment.detail).trim();
    final canChange = widget.onChangePayment != null;
    return _rowA(
      key: const ValueKey('set-pickup-pay-row'),
      onTap: canChange ? _changePayment : null,
      leading: _payment.brand == 'cash'
          ? Image.asset(
              AppAssets.payInCarV38,
              key: const ValueKey('set-pickup-pay-in-car'),
              width: 26,
              height: 26,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            )
          : SizedBox(
              width: _aIconColumn,
              height: 24,
              child: FittedBox(child: widget.brandMark(_payment.brand)),
            ),
      title: Text(name, style: _a(15.5)),
      subtitle: detail.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                detail,
                key: split.usesWallet
                    ? const ValueKey('set-pickup-wallet-part')
                    : null,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _a(13, color: _aGrey),
              ),
            ),
      trailing: canChange
          ? const Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: Color(0xFFB0B0B5),
            )
          : null,
    );
  }

  /// Confirm: black, the label at the start and the price at the end.
  Widget _confirmButtonA() {
    final fare = _fare;
    final label =
        widget.confirmLabel ??
        context.l10n.confirmRideCategory(rideNameFor(widget.ride.name));
    final price = fare.format(fare.totalKr);
    return Semantics(
      button: true,
      enabled: _usable,
      label: '$label, $price',
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton(
          key: const ValueKey('set-pickup-confirm'),
          onPressed: _usable ? () => unawaited(_confirm()) : null,
          style: FilledButton.styleFrom(
            backgroundColor: _aInk,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: _confirmWaiting
              ? const SizedBox(
                  key: ValueKey('set-pickup-confirm-waiting'),
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _a(16.5, strong: true, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      price,
                      key: const ValueKey('set-pickup-confirm-price'),
                      style: _a(16.5, strong: true, color: Colors.white),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

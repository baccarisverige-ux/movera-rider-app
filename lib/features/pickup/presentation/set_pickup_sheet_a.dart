part of 'set_pickup_page.dart';

// Owner 2026-12-12: the confirm sheet as mockup Option A (the clean list),
// on [SetPickupPage.optionA]; revised the same day: the ride row is the car,
// name and seats only, and the button says "Confirm pickup", centred, no
// price. Sheet down: the ride row, the pickup row and Confirm; sheet up adds the pickup spots, bags and payment. The sheet as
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
  /// name and the blue seats; nothing else (owner 2026-12-12: no times and
  /// no price here). A tap goes back to the categories when allowed.
  Widget _rideRowA() {
    final ride = widget.ride;
    final id = ride.rideId ?? ride.name.trim().toLowerCase();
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
              ],
            ),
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
      // Review 2026-12-12: each segment is a 44 pt tap target; the track
      // and the pill keep their size (32 / 26 pt).
      trailing: SizedBox(
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Center(
                child: Container(
                  key: const ValueKey('set-pickup-bags-track'),
                  height: 32,
                  decoration: BoxDecoration(
                    color: _aWash,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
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
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              height: 26,
                              constraints: const BoxConstraints(minWidth: 46),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _bags == i
                                    ? Colors.white
                                    : Colors.transparent,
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
                              child: Text(
                                labels[i],
                                style: _a(13.5, strong: _bags == i),
                              ),
                            ),
                          ),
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
    // PROMOTIONS (0.18.213): the promotion is still named, on the pay row's
    // line (the ride row shows no price since owner 2026-12-12).
    final notes = [
      if (fare.discountKr > 0)
        Text(
          fare.promotionPercent == null
              ? context.l10n.promotion
              : context.l10n.promotionPercent('${fare.promotionPercent}'),
          key: const ValueKey('set-pickup-promotion'),
          style: _a(13, color: _aAccent),
        ),
      if (_requoting)
        Text(
          context.l10n.updatingPrice,
          key: const ValueKey('set-pickup-requoting'),
          style: _a(13, color: _aGrey),
        ),
    ];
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
      subtitle: detail.isEmpty && notes.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      key: split.usesWallet
                          ? const ValueKey('set-pickup-wallet-part')
                          : null,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _a(13, color: _aGrey),
                    ),
                  ...notes,
                ],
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

  /// What the rider pays, in minor units (the total; a wallet part is the
  /// rider's own money and does not change it).
  int _paysMinor(SetPickupFare fare) =>
      Money.fromLegacyMajor(fare.totalKr, fare.currency).amountMinor;

  /// Review 2026-12-12: the price the sheet opened with (Choose your
  /// ride's) and the one Confirm would book differ.
  bool get _priceChangedA =>
      _paysMinor(_fare) != _paysMinor(widget.fare) ||
      _fare.currency != widget.fare.currency;

  /// Said once by a screen reader when a new price (or a failed update)
  /// appears.
  void _announceNewPriceA(SetPickupFare before) {
    final String? said;
    if (_requoteFailed) {
      said = context.l10n.confirmSheetPriceFailed;
    } else if (_priceChangedA &&
        (_paysMinor(before) != _paysMinor(_fare) ||
            before.currency != _fare.currency)) {
      said =
          '${context.l10n.newPrice} ${_fare.format(_fare.totalKr)}, '
          '${widget.fare.format(widget.fare.totalKr)}';
    } else {
      said = null;
    }
    if (said == null) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        said,
        Directionality.of(context),
      ),
    );
  }

  /// Above Confirm, so it shows with the sheet down as well as up: the new
  /// price (the old one struck through) when it differs from the price the
  /// rider chose, or that it could not be updated (Try again). Nothing
  /// while the price is the same (owner: only "Confirm pickup").
  Widget _priceNoticeA() {
    final Widget? line;
    if (_requoteFailed) {
      line = Row(
        key: const ValueKey('set-pickup-price-failed'),
        children: [
          Expanded(
            child: Text(
              context.l10n.confirmSheetPriceFailed,
              style: _a(14, color: _aGrey),
            ),
          ),
          TextButton(
            key: const ValueKey('set-pickup-price-retry'),
            onPressed: _requoting ? null : () => unawaited(_requote()),
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            child: Text(
              context.l10n.tryAgain,
              style: _a(14, strong: true, color: _aAccent),
            ),
          ),
        ],
      );
    } else if (_priceChangedA &&
        !_requoting &&
        SetPickupPage.mockPriceVariant == 'B') {
      // Mockup B: a quiet line, the new price is on the button.
      line = Text(
        key: const ValueKey('set-pickup-new-price'),
        '${context.l10n.newPrice} · ${_mockWas(context)} '
        '${widget.fare.format(widget.fare.totalKr)}',
        textAlign: TextAlign.center,
        style: _a(13.5, color: _aGrey),
      );
    } else if (SetPickupPage.mockPriceVariant != 'line') {
      line = null;
    } else if (_priceChangedA && !_requoting) {
      line = Semantics(
        container: true,
        label:
            '${context.l10n.newPrice} ${_fare.format(_fare.totalKr)}, '
            '${widget.fare.format(widget.fare.totalKr)}',
        excludeSemantics: true,
        child: Row(
          key: const ValueKey('set-pickup-new-price'),
          children: [
            Text(context.l10n.newPrice, style: _a(15, strong: true)),
            const Spacer(),
            Text(
              widget.fare.format(widget.fare.totalKr),
              key: const ValueKey('set-pickup-old-price'),
              style: _a(14, color: _aGrey).copyWith(
                decoration: TextDecoration.lineThrough,
                decorationColor: _aGrey,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _fare.format(_fare.totalKr),
              key: const ValueKey('set-pickup-new-price-amount'),
              style: _a(16, strong: true),
            ),
          ],
        ),
      );
    } else {
      line = null;
    }
    if (line == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
      child: line,
    );
  }

  /// Confirm: black, "Confirm pickup" centred, no price (owner
  /// 2026-12-12).
  Widget _confirmButtonA() {
    final label = widget.confirmLabel ?? context.l10n.confirmSheetPickup;
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        key: const ValueKey('set-pickup-confirm'),
        // Review 2026-12-12: not while the price is being updated or could
        // not be updated (the rider would book a price not shown).
        onPressed: _usable && !_requoting && !_requoteFailed
            ? () => unawaited(_confirm())
            : null,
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
            : SetPickupPage.mockPriceVariant != 'line' && _requoting
            ? Text(
                context.l10n.updatingPrice,
                key: const ValueKey('set-pickup-confirm-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _a(16.5, strong: true, color: _aGrey),
              )
            : SetPickupPage.mockPriceVariant != 'line' &&
                  _priceChangedA &&
                  !_requoteFailed
            // Mockup A/B: the price is never cut; the words give way.
            ? Row(
                key: const ValueKey('set-pickup-confirm-label'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _a(16.5, strong: true, color: Colors.white),
                    ),
                  ),
                  Text(
                    ' · ${_fare.format(_fare.totalKr)}',
                    maxLines: 1,
                    softWrap: false,
                    style: _a(16.5, strong: true, color: Colors.white),
                  ),
                ],
              )
            : Text(
                label,
                key: const ValueKey('set-pickup-confirm-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _a(16.5, strong: true, color: Colors.white),
              ),
      ),
    );
  }

  /// Mockup only: "was" in the three languages (no l10n key yet).
  String _mockWas(BuildContext context) => switch (L10n.code) {
    'sv' => 'var',
    'fr' => 'avant',
    _ => 'was',
  };
}

part of 'set_pickup_page.dart';

// Owner 2026-12-12: the confirm sheet as mockup Option A (the clean list),
// on [SetPickupPage.optionA]; revised the same day: the ride row is the car,
// name and seats only, and the button says "Confirm and pay", centred, no
// price. Sheet down: the ride row, the pickup row and Confirm; sheet up adds the pickup spots, bags and payment. The sheet as
// it was stays in set_pickup_sheet.dart (Rule 21).
//
// Payment screens D-6 (owner picture Bs, 2026-12-15/16): the compact
// redraw: "4 seats" in grey, "Change" underlined, text-only spot chips
// (the chosen one outlined), outlined bags pill, Pay in car with the green
// cash note, "⌄", "Cash or card to the driver" and the profile chip.
// Confirm and its price states stay as they were (owner: keep as today).

/// Option A's one calm palette: ink, one grey, hairlines, one accent.
const Color _aInk = RiderLook.ink;
const Color _aGrey = RiderLook.muted;
const Color _aHair = RiderLook.line;
const Color _aWash = RiderLook.card;

/// Confirm while the price is updating or could not be updated (review
/// 2026-12-13): grey, with dark text that stays readable (about 7:1).
const Color _aDisabled = RiderLook.cardLine;
const Color _aDisabledInk = Color(0xFF48484A);
const Color _aAccent = RiderLook.blueText;
const Color _aPickup = Color(0xFF079A60);
const Color _aPickupRing = Color(0xFFDCEFE6);

/// The icon column of the rows (the texts start after it, all aligned).
const double _aIconColumn = 30;
const double _aIconGap = 14;

/// D-6 (picture Bs): the rows' vertical padding, more compact than before.
const double _aRowPad = 11;

/// Large text (job C2): from this text scale the ride's name, the pickup
/// address and the sheet's scrolling change (as the app's other large-text
/// layouts, 1.6); the stored pictures below it stay as they are.
const double _largeTextFromA = 1.6;

/// D-6: the profile chip reads the profile again when the rider comes back
/// from the payment page (one notifier per sheet).
final Expando<ValueNotifier<int>> _aProfileReloads = Expando('profileReload');

extension _SetPickupSheetA on _SetPickupPageState {
  /// Two weights only: regular and semibold.
  TextStyle _a(double size, {bool strong = false, Color color = _aInk}) =>
      moveraFont(
        fontSize: size,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: color,
        height: 1.25,
      );

  /// D-6 (picture Bs): the rows keep the sheet's 20 pt right inset; only
  /// the hairlines run to the sheet's right edge.
  List<Widget> _sheetListA() => [
    _insetA(_rideRowA()),
    _hairlineA(),
    _insetA(_pickupRowA()),
    _reveal(0.15, 0.75, _insetA(_spotChipsA())),
    _reveal(0.25, 0.85, _hairlineA(indent: _aIconColumn + _aIconGap)),
    _reveal(0.25, 0.85, _insetA(_bagsRowA())),
    _reveal(0.4, 1.0, _hairlineA(indent: _aIconColumn + _aIconGap)),
    _reveal(0.4, 1.0, _insetA(_payRowA())),
  ];

  /// The handle keeps its place in Option A (the sheet's right inset moved
  /// onto the rows); the old sheet's tree stays as it was.
  Widget _handleInsetA(Widget handle) =>
      SetPickupPage.optionA ? _insetA(handle) : handle;

  Widget _insetA(Widget row) =>
      Padding(padding: const EdgeInsets.only(right: 20), child: row);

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
    // Large text (job C2, session A 15:05): from text 1.6 (the app's large
    // text) the name and the seats wrap, so the name is never squeezed
    // away. Below, one line as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeTextFromA;
    final seats = Text(
      context.l10n.rideSeatsSpoken(ride.seats),
      key: const ValueKey('set-pickup-seats'),
      maxLines: 1,
      style: _a(14.5, color: _aGrey),
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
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
                if (large)
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(rideNameFor(ride.name), style: _a(17, strong: true)),
                      seats,
                    ],
                  )
                else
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
                      const SizedBox(width: 10),
                      // D-6 (picture Bs): "4 seats" in grey text.
                      seats,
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
      padding: const EdgeInsets.symmetric(vertical: _aRowPad),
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
    // Large text (job C2, session A 15:05): from text 1.6 the address
    // wraps instead of ending in "…". Below, one line as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeTextFromA;
    final line = _reveal(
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
    );
    // D-6 (picture Bs): "Change" in ink, underlined. Large text: under the
    // address, so the address has the row's whole width.
    final change = Text(
      context.l10n.change,
      key: const ValueKey('set-pickup-change'),
      style: _a(
        14.5,
        strong: true,
      ).copyWith(decoration: TextDecoration.underline, decorationColor: _aInk),
    );
    final title = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Text(
        // B3 (finder 2026-11-07): "Pickup location" in the app language.
        L10n.place(_address),
        key: ValueKey(_address),
        maxLines: large ? null : 1,
        overflow: large ? null : TextOverflow.ellipsis,
        style: _a(15.5),
      ),
    );
    if (large) {
      // Large text: the dot above, then the address with the row's whole
      // width (a long word stays whole), its line and "Change".
      return InkWell(
        key: const ValueKey('set-pickup-address-row'),
        onTap: _searchAddress,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: _aRowPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_pickupDotA(), title, line, change],
          ),
        ),
      );
    }
    return _rowA(
      key: const ValueKey('set-pickup-address-row'),
      onTap: _searchAddress,
      leading: _pickupDotA(),
      title: title,
      subtitle: line,
      trailing: change,
    );
  }

  /// The pickup spots of the address (Main entrance, …) and "On map", as
  /// quiet chips under the pickup row. D-6 (picture Bs): the spots are text
  /// only; the chosen one is white with an ink outline, the others grey.
  Widget _spotChipsA() {
    Widget chip(
      String label,
      VoidCallback onTap, {
      IconData? icon,
      bool selected = false,
      Key? key,
    }) {
      const fg = _aInk;
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
        side: selected
            ? const BorderSide(color: RiderLook.blue, width: 1.5)
            : BorderSide.none,
      );
      return Padding(
        key: key,
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: selected ? Colors.white : _aWash,
          shape: shape,
          child: InkWell(
            customBorder: shape,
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
                  Text(
                    label,
                    style: _a(14, strong: selected, color: fg),
                  ),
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
        bottom: 10,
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

  /// The bags row at large text: the title, then the choices in a track
  /// that wraps to a new line when they do not fit side by side.
  Widget _bagsRowLargeA(List<String> labels) {
    return KeyedSubtree(
      key: const ValueKey('set-pickup-bags-row'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: _aRowPad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: _aIconColumn,
                  child: Center(
                    child: RiderIconSpot(
                      RiderDrawing.bags.asset,
                      box: 21,
                      size: 30,
                    ),
                  ),
                ),
                const SizedBox(width: _aIconGap),
                Expanded(child: Text(context.l10n.notesBags, style: _a(15.5))),
              ],
            ),
            const SizedBox(height: 6),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2.0,
              child: Container(
                key: const ValueKey('set-pickup-bags-track'),
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: _aWash,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Wrap(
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
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Center(
                              widthFactor: 1,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                constraints: const BoxConstraints(
                                  minWidth: 46,
                                  minHeight: 26,
                                ),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _bags == i
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: _bags == i
                                        ? RiderLook.blue
                                        : Colors.transparent,
                                    width: 1.5,
                                  ),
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
            ),
          ],
        ),
      ),
    );
  }

  /// Bags: a small segmented control; the choice is a white pill. D-6
  /// (picture Bs): the pill has an ink outline instead of a shadow.
  Widget _bagsRowA() {
    final labels = _bagLabels;
    // Large text (job C7 (b)): from text 1.6 the choices go under the title
    // and grow with their text (held at 2.0, as in a button); below 1.6 the
    // row is exactly as before.
    if (MediaQuery.textScalerOf(context).scale(1) >= _largeTextFromA) {
      return _bagsRowLargeA(labels);
    }
    return _rowA(
      key: const ValueKey('set-pickup-bags-row'),
      leading: RiderIconSpot(RiderDrawing.bags.asset, box: 21, size: 30),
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
                                border: Border.all(
                                  color: _bags == i
                                      ? RiderLook.blue
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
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

  /// Payment: the method's icon, its name with "⌄", the wallet part when
  /// the wallet pays some, and (Business profile switched on) the profile
  /// chip. D-6 (picture Bs): Pay in car has the green cash note and "Cash or
  /// card to the driver"; a tap on the row or the chip opens the payment
  /// page as before.
  Widget _payRowA() {
    final fare = _fare;
    final split = fare.split;
    final name = paymentNameFor(_payment.brand, _payment.name);
    final detail = split.usesWallet
        ? '${context.l10n.moveraWallet} -${split.walletLabel} · '
              '${split.paidByWallet ? context.l10n.nothingMoreToPay : split.remainderLabel}'
        : _payment.brand == 'cash'
        ? context.l10n.payInCarCashOrCard
        : paymentDetailFor(_payment.brand, _payment.detail).trim();
    final canChange = widget.onChangePayment != null;
    final reload = _aProfileReloads[this] ??= ValueNotifier<int>(0);
    Future<void> change() async {
      await _changePayment();
      reload.value++;
    }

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
      onTap: canChange ? () => unawaited(change()) : null,
      leading: _payment.brand == 'cash'
          ? const ExcludeSemantics(
              child: PayInCarIcon(key: ValueKey('set-pickup-pay-in-car')),
            )
          : SizedBox(
              width: _aIconColumn,
              height: 24,
              child: FittedBox(child: widget.brandMark(_payment.brand)),
            ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // D-6 (picture Bs): regular weight, as "Bags".
              style: _a(15.5),
            ),
          ),
          if (canChange)
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              key: ValueKey('set-pickup-pay-more'),
              size: 20,
              color: _aInk,
            ),
        ],
      ),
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _a(13, color: _aGrey),
                    ),
                  ...notes,
                ],
              ),
            ),
      trailing: RideProfileChip.enabled()
          ? Padding(
              padding: const EdgeInsets.only(left: 10),
              child: RideProfileChip(
                key: const ValueKey('set-pickup-profile-chip'),
                onTap: canChange ? () => unawaited(change()) : null,
                reload: reload,
                // A narrow phone keeps the method's name whole.
                compact: MediaQuery.sizeOf(context).width < 360,
              ),
            )
          : null,
    );
  }

  /// Said once by a screen reader when a new price (or a failed update)
  /// appears.
  void _announceNewPriceA(SetPickupFare before) {
    final String? said;
    if (_requoteFailed) {
      said = context.l10n.confirmSheetPriceFailed;
    } else if (_flashPrice && _buttonPriceA(_fare) != _buttonPriceA(before)) {
      // Said once: the same price again after another move is not repeated.
      said = '${context.l10n.newPrice} ${_buttonPriceA(_fare)}';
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

  /// Above Confirm, so it shows with the sheet down as well as up: that the
  /// price could not be updated (Try again). A new price is on Confirm
  /// itself (owner 2026-12-13, design A).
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
    } else {
      line = null;
    }
    if (line == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
      child: line,
    );
  }

  /// The price on Confirm (owner 2026-12-13): "231 kr" for a whole amount,
  /// "231,50 kr" otherwise ([formatMoneyOnConfirmButton], used only here).
  /// Paid in the car: "165,00 kr" (the owner's picture, decision 249).
  String _buttonPriceA(SetPickupFare fare) => _paidInCar
      ? fare.format(fare.totalKr)
      : formatMoneyOnConfirmButton(
          Money.fromLegacyMajor(fare.totalKr, fare.currency),
        );

  /// The rider pays all of it to the driver: the button never says pay.
  bool get _paidInCar =>
      paidInCar(_payment.brand, walletMinor: _fare.split.walletMinor);

  /// Confirm: black, "Confirm and pay" centred, no price while it is the
  /// price the rider chose (owner 2026-12-12); a new price goes on the
  /// button, "Confirm and pay · 231 kr" (owner 2026-12-13, design A).
  Widget _confirmButtonA() {
    final label =
        widget.confirmLabel ??
        (_paidInCar
            ? context.l10n.confirmSheetShort
            : context.l10n.confirmSheetPickup);
    // Large text (job C2): above 1.0 the text inside Confirm is held at
    // 2.0 (never under), the words may take two lines and the button grows
    // from 56 to fit. At 1.0 it is the 56 pt one-line button as before.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1;
    final button = _confirmFilledA(label, large);
    if (!large) {
      return SizedBox(width: double.infinity, height: 56, child: button);
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _confirmMaxTextScaleA,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: double.infinity,
          minHeight: 56,
        ),
        child: button,
      ),
    );
  }

  /// Large text (job C2): the text inside Confirm is never held under 2.0.
  static const _confirmMaxTextScaleA = 2.0;

  Widget _confirmFilledA(String label, bool large) {
    // The new look's button (owner 2026-12-23); grey while the map moves.
    final spot = _spotLook;
    final style = spot
        ? moveraFont(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -.25,
            color: Colors.white,
            height: 1.25,
          )
        : _a(16.5, strong: true, color: Colors.white);
    return FilledButton(
      key: const ValueKey('set-pickup-confirm'),
      // Review 2026-12-12: not while the price is being updated or could
      // not be updated (the rider would book a price not shown).
      // Owner 2026-12-14: a tap continues while calculating and while the
      // price shows; only a failed update waits (Try again).
      onPressed: _usable && !_requoteFailed && !(spot && _mapMoving)
          ? () => unawaited(_confirm())
          : null,
      style: FilledButton.styleFrom(
        backgroundColor: _aInk,
        // Review 2026-12-13: a readable disabled state (updating, failed).
        disabledBackgroundColor: spot && !_requoteFailed
            ? _spotGrey
            : _aDisabled,
        padding: large
            ? const EdgeInsets.symmetric(horizontal: 20, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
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
          : _requoting
          ? SetPickupCalculating(
              key: const ValueKey('set-pickup-confirm-calculating'),
              label: context.l10n.confirmSheetCalculating,
              style: style,
            )
          : _flashPrice && !_requoteFailed
          ? _labelWithPriceA(label, large, style)
          : Text(
              label,
              key: const ValueKey('set-pickup-confirm-label'),
              maxLines: large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: style.copyWith(
                color: _requoteFailed
                    ? _aDisabledInk
                    : spot && (_mapMoving || !_usable)
                    ? _spotGreyInk
                    : null,
              ),
            ),
    );
  }

  /// "Confirm and pay · 231 kr". The price is never cut (review
  /// 2026-12-13): when the words and the price do not fit on one line (a
  /// long price, large text, a narrow phone), the shorter word is used,
  /// "Confirm · 1 234,50 kr"; if even that does not fit, the line is
  /// scaled down to the button, never ellipsized.
  Widget _labelWithPriceA(String label, bool large, TextStyle style) {
    final price = ' · ${_buttonPriceA(_fare)}';
    return LayoutBuilder(
      builder: (context, constraints) {
        double width(String text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        final fits = width('$label$price') <= constraints.maxWidth;
        final words = fits ? label : context.l10n.confirmSheetShort;
        // Large text (job C2): at 2.0 and up, when even the shorter word
        // and the price do not fit on one line, the words go on top and the
        // amount has a line of its own, whole and never cut.
        if (large &&
            !fits &&
            MediaQuery.textScalerOf(context).scale(1) >=
                _confirmMaxTextScaleA &&
            width('$words$price') > constraints.maxWidth) {
          return _labelOverPriceA(label, style);
        }
        return FittedBox(
          key: const ValueKey('set-pickup-confirm-label'),
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                words,
                key: const ValueKey('set-pickup-confirm-words'),
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
              Text(
                price,
                key: const ValueKey('set-pickup-confirm-price'),
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Large text (job C2): "Confirm and pay" (two lines at most) over the
  /// amount, which keeps one line; only an amount wider than the button is
  /// scaled down, never cut.
  Widget _labelOverPriceA(String label, TextStyle style) {
    return Column(
      key: const ValueKey('set-pickup-confirm-label'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          key: const ValueKey('set-pickup-confirm-words'),
          maxLines: 2,
          textAlign: TextAlign.center,
          style: style,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _buttonPriceA(_fare),
            key: const ValueKey('set-pickup-confirm-price'),
            maxLines: 1,
            softWrap: false,
            style: style,
          ),
        ),
      ],
    );
  }
}

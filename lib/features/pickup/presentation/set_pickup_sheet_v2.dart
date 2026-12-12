part of 'set_pickup_page.dart';

// Owner 2026-12-12 (mockup before building): the redesigned confirm sheet,
// on [SetPickupPage.redesign]. The sheet as it was stays in
// set_pickup_sheet.dart (Rule 21).

/// The category list's look (select_ride_v38_style.dart): its chosen row's
/// black frame, the blue seats person and the grey time line.
const Color _v2Frame = Color(0xFF000000);
const double _v2FrameWidth = 2.6;
const double _v2Radius = 13;
const Color _v2SeatBlue = Color(0xFF1A4FD6);
const Color _v2Grey = Color(0xFF6C6C70);

/// The search screen's address box (route_picker_fields.dart): 1.6 pt
/// #079A60, radius 18, 48 pt rows, the pickup dot in a pale ring.
const Color _v2PlanGreen = Color(0xFF079A60);
const Color _v2PickupRing = Color(0xFFDCEFE6);

/// The chosen bags answer is black (not navy) on a light track.
const Color _v2Track = Color(0xFFF2F4F5);

/// Owner 2026-12-12: Pay in car is the owner's final icon (IMG_9643,
/// receipt + dark card with the green stripe, decided 2026-12-05), the
/// one the Choose a ride pay row shows, as small as the row icons.
const double _v2PayInCarSize = 28;

extension _SetPickupSheetV2 on _SetPickupPageState {
  TextStyle _roboto(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = _v2Frame,
    double? height,
  }) => GoogleFonts.roboto(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
  );

  /// The chosen category as its row on the category list: the same car
  /// picture, the name and the blue seats, in the black frame.
  Widget _rideHeaderV2() {
    final ride = widget.ride;
    final id = ride.rideId ?? ride.name.trim().toLowerCase();
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Container(
        key: const ValueKey('set-pickup-ride-card'),
        padding: const EdgeInsets.fromLTRB(8 - _v2FrameWidth / 2, 10, 6, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_v2Radius),
          border: Border.all(color: _v2Frame, width: _v2FrameWidth),
        ),
        child: Row(
          children: [
            RidePicture(
              key: const ValueKey('set-pickup-ride-picture'),
              rideId: id,
              imageKey: ride.image,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          rideNameFor(ride.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _roboto(17, weight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Semantics(
                        label: context.l10n.rideSeatsSpoken(ride.seats),
                        excludeSemantics: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Transform.translate(
                              offset: const Offset(0, 2.2),
                              child: const Icon(
                                Icons.person_rounded,
                                key: ValueKey('set-pickup-seats-person'),
                                size: 14,
                                color: _v2SeatBlue,
                              ),
                            ),
                            const SizedBox(width: 1),
                            Text(
                              '${ride.seats}',
                              style: _roboto(11, weight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _timesLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _roboto(13.5, color: _v2Grey),
                  ),
                ],
              ),
            ),
            if (widget.showChangeCategory)
              TextButton(
                key: const ValueKey('set-pickup-change-category'),
                onPressed: () {
                  if (!_held) Navigator.pop(context);
                },
                child: Text(
                  context.l10n.placesChangeCategory,
                  style: _text(13, weight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The pickup as the search screen's address field: one green box, the
  /// pickup dot, the address on its line, "Change" at the end.
  Widget _pickupCardV2() {
    final spot = _selectedSpot;
    final subtitle = _resolving
        ? context.l10n.findingTheAddress
        : spot != null
        ? spot.subtitle
        : _atCurrentLocation
        ? context.l10n.yourCurrentLocation
        : context.l10n.dragMapToAdjust;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('set-pickup-address-field'),
        borderRadius: BorderRadius.circular(18),
        onTap: _searchAddress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _v2PlanGreen, width: 1.6),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: _v2PickupRing,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: const BoxDecoration(
                          color: _v2PlanGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        L10n.place(_address),
                        key: ValueKey(_address),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _text(15, weight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(12, color: _SetPickupPageState._muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                context.l10n.change,
                style: _text(
                  13.5,
                  weight: FontWeight.w600,
                  color: _v2PlanGreen,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Bags as one light track; the chosen answer is black.
  Widget _bagsRowV2() {
    final labels = _bagLabels;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          const Icon(
            Icons.luggage_outlined,
            color: _SetPickupPageState._ink,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.bagsQuestion,
              style: _text(14.5, weight: FontWeight.w500),
            ),
          ),
          Container(
            key: const ValueKey('set-pickup-bags-track'),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _v2Track,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                    selected: _bags == i,
                    button: true,
                    child: GestureDetector(
                      key: ValueKey('set-pickup-bags-$i'),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        // ignore: invalid_use_of_protected_member
                        setState(() => _bags = i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        constraints: const BoxConstraints(minWidth: 48),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _bags == i ? Colors.black : Colors.transparent,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Text(
                          labels[i],
                          style: _text(
                            13.5,
                            weight: _bags == i
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _bags == i
                                ? Colors.white
                                : _SetPickupPageState._ink,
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
    );
  }

  /// Pay in car: the owner's receipt-and-card icon, row-icon size.
  Widget _paymentMarkV2(String brand) {
    if (brand != 'cash') return widget.brandMark(brand);
    return Image.asset(
      AppAssets.payInCarV38,
      key: const ValueKey('set-pickup-pay-in-car'),
      width: _v2PayInCarSize,
      height: _v2PayInCarSize,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      excludeFromSemantics: true,
    );
  }
}

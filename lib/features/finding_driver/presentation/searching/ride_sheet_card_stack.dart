import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_race.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/pay_card_words.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Owner 2026-11-30 (other-sheets mockups all-3-v2.png, decision 1): the same
/// 3D card stack at the bottom of the driver-on-the-way, driver-arrived and
/// on-trip sheets, with the zone's searchingSheet settings.
class RideSheetCardStack extends StatefulWidget {
  const RideSheetCardStack({
    super.key,
    required this.rideId,
    required this.paymentName,
    this.onDetails,
    this.driverAssigned = true,
    this.active = true,
    this.payInCar = true,
    this.row = false,
  });

  /// The cards side by side ([SearchingCardStack.row]).
  final bool row;

  final String? rideId;

  /// The ride's payment method now; null = paid in the car. Null when the
  /// sheet opens: the "Pay in the car" card is among the cards, and after a
  /// change of method it stays with other words ([rideCards]).
  final String? paymentName;

  /// Opens the ride's details (the payment card's button after a change).
  final VoidCallback? onDetails;
  final bool driverAssigned;

  /// False once the ride ends: an open game closes.
  final bool active;

  /// False: the "Pay in the car" card is not true for this ride.
  final bool payInCar;

  @override
  State<RideSheetCardStack> createState() => _RideSheetCardStackState();
}

class _RideSheetCardStackState extends State<RideSheetCardStack> {
  /// Owner 2026-12-03: Movera Race inside the 4th card.
  final MoveraRaceController _race = MoveraRaceController();
  late final bool _payInCarCard;

  List<SearchingCardSettings> get _cards => rideCards(
    SearchingSheetSettings.current,
    withPayCard: _payInCarCard,
    method: widget.paymentName,
    l10n: context.l10n,
  );
  final GlobalKey _stackKey = GlobalKey(debugLabel: 'ride-sheet-cards');

  @override
  void initState() {
    super.initState();
    _payInCarCard = widget.paymentName == null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_payInCarCard) preparePayCardImage(context);
  }

  @override
  void didUpdateWidget(covariant RideSheetCardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _race.close();
      });
    }
  }

  @override
  void dispose() {
    _race.dispose();
    super.dispose();
  }

  void _action(String id) {
    switch (id) {
      case 'safety':
        unawaited(
          showRideSafetyKit(
            context,
            rideId: widget.rideId,
            driverAssigned: widget.driverAssigned,
          ),
        );
      case 'payment':
        if (widget.paymentName == null) {
          unawaited(showPayInCarInfo(context));
        } else {
          widget.onDetails?.call();
        }
      case 'places':
        unawaited(
          Navigator.push<void>(context, RightToLeftTransition(SavedPlaces())),
        );
      case 'game':
        _race.openGame(
          frontIsGame: moveraRaceFrontIsGame(
            _stackKey,
            _cards.map((c) => c.id).toList(),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: _stackKey,
    child: widget.row
        ? LayoutBuilder(
            builder: (context, room) => _cardsOf(
              SearchingCardStack.rowHeight(
                context,
                _cards,
                Localizations.localeOf(context).languageCode,
                room.maxWidth,
              ),
            ),
          )
        : _cardsOf(360),
  );

  Widget _cardsOf(double height) {
    final sheet = SearchingSheetSettings.current;
    return MoveraRaceInCard(
      race: _race,
      stackKey: _stackKey,
      cardHeight: height,
      stack: SearchingCardStack(
        key: const ValueKey('ride-sheet-card-stack'),
        cards: _cards,
        lang: Localizations.localeOf(context).languageCode,
        autoAdvanceSeconds: sheet.autoAdvanceSeconds,
        cardHeight: height,
        row: widget.row,
        swipeBlocked: _race.capturing,
        onAction: _action,
      ),
    );
  }
}

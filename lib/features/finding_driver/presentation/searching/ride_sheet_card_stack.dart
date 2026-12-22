import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_race.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Owner 2026-11-30 (other-sheets mockups all-3-v2.png, decision 1): the same
/// 3D card stack at the bottom of the driver-on-the-way, driver-arrived and
/// on-trip sheets, with the zone's searchingSheet settings.
class RideSheetCardStack extends StatefulWidget {
  const RideSheetCardStack({
    super.key,
    required this.rideId,
    required this.payInCar,
    this.driverAssigned = true,
    this.active = true,
  });

  final String? rideId;

  /// The ride is paid in the car. Read once, when the sheet opens: only then
  /// the "Pay in the car" card is among the cards; a later change of method
  /// leaves the list as it is, so nothing jumps.
  final bool payInCar;
  final bool driverAssigned;

  /// False once the ride ends: an open game closes.
  final bool active;

  @override
  State<RideSheetCardStack> createState() => _RideSheetCardStackState();
}

class _RideSheetCardStackState extends State<RideSheetCardStack> {
  /// Owner 2026-12-03: Movera Race inside the 4th card.
  final MoveraRaceController _race = MoveraRaceController();
  late final bool _payInCarCard;

  List<SearchingCardSettings> get _cards => [
    for (final card in SearchingSheetSettings.current.shown)
      if (_payInCarCard || card.id != 'payment') card,
  ];
  final GlobalKey _stackKey = GlobalKey(debugLabel: 'ride-sheet-cards');

  @override
  void initState() {
    super.initState();
    _payInCarCard = widget.payInCar;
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
        unawaited(showPayInCarInfo(context));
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
  Widget build(BuildContext context) {
    final sheet = SearchingSheetSettings.current;
    return KeyedSubtree(
      key: _stackKey,
      child: MoveraRaceInCard(
        race: _race,
        stackKey: _stackKey,
        stack: SearchingCardStack(
          key: const ValueKey('ride-sheet-card-stack'),
          cards: _cards,
          lang: Localizations.localeOf(context).languageCode,
          autoAdvanceSeconds: sheet.autoAdvanceSeconds,
          swipeBlocked: _race.capturing,
          onAction: _action,
        ),
      ),
    );
  }
}

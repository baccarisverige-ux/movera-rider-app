import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The zone's cards of one ride. The "Pay in the car" card is there only
/// when the ride was paid in the car at the start ([withPayCard]), so the
/// list never changes under the rider's finger. After a change to another
/// method it stays in its place and says what is true (owner 2026-12-22 "it
/// must show the same selected payment method"): [method]'s name and that
/// nothing is paid in the car. [method] null = paid in the car.
List<SearchingCardSettings> rideCards(
  SearchingSheetSettings sheet, {
  required bool withPayCard,
  required String? method,
  required AppLocalizations l10n,
}) => [
  for (final card in sheet.shown)
    if (card.id != 'payment')
      card
    else if (withPayCard)
      method == null
          ? card
          : SearchingCardSettings(
              id: card.id,
              image: card.image,
              title: {'en': method},
              text: {'en': l10n.payCardInApp},
              button: {'en': l10n.rideDetails},
            ),
];

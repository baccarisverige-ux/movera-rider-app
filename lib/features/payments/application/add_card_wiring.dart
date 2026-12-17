import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/payments/application/add_card_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';

/// D-3: the app's saved cards (Add Payment Method's "Your cards").
SavedCardsController appSavedCards() => AppScope.instance.savedCards;

/// D-3: the Add card page's controller (setup-intent, Stripe's own confirm,
/// the saved cards read again after the save).
AddCardController appAddCardController() {
  final scope = AppScope.instance;
  return AddCardController(
    setup: scope.cardSetup,
    confirm: stripeConfirmCardSetup,
    refreshCards: scope.savedCards.load,
  );
}

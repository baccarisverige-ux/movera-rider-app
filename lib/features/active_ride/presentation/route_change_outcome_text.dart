import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// The one line the rider reads when the driver's answer to her new route
/// came (G7 decision 3).
String routeChangeOutcomeText(AppLocalizations l10n, TripRouteChange outcome) {
  if (outcome.accepted) return l10n.g7RouteAccepted;
  if (outcome.status == 'withdrawn') return l10n.g7RouteWithdrawn;
  if (outcome.status == 'expired' && outcome.answeredBy == 'driver') {
    // L-ROUTE-CHANGE-EXPIRED-WORDS: she boarded before the driver's yes and
    // the server did not make the new route (0057d486): not a timeout.
    return l10n.g7RouteNotMadeAfterYes;
  }
  if (outcome.status == 'expired') {
    // Deep-fix 2026-11-02: no answer in time is not a refusal.
    return l10n.g7RouteExpired;
  }
  return l10n.g7RouteRefused;
}

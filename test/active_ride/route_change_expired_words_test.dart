// L-ROUTE-CHANGE-EXPIRED-WORDS (rider part, ANSWERS.md 23:39): she boards
// before the driver says yes; the server (0057d486) then does not make the
// new route and ends the change as "expired" after the driver's yes. The
// rider is told in one short line that the route did not change and that she
// can ask for a new price, never "the driver did not answer in time". A
// change that ran out (answeredBy system) keeps today's words.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_outcome_text.dart';
import 'package:movera_rider/l10n/l10n.dart';

TripRouteChange _change(String status, {String? by}) =>
    TripRouteChange.fromWire({
      'changeId': 'c1',
      'status': status,
      'answeredBy': ?by,
    })!;

void main() {
  for (final (lang, line) in const [
    ('en', 'Your route did not change. You can ask for a new price.'),
    ('sv', 'Din rutt ändrades inte. Du kan be om ett nytt pris.'),
    (
      'fr',
      "Votre itinéraire n'a pas changé. Vous pouvez demander un nouveau prix.",
    ),
  ]) {
    test('$lang: expired after the driver\'s yes says the route did not '
        'change and a new price can be asked', () {
      L10n.use(lang);
      final l10n = L10n.current;
      expect(
        routeChangeOutcomeText(l10n, _change('expired', by: 'driver')),
        line,
      );
      // The change that ran out keeps today's words.
      expect(
        routeChangeOutcomeText(l10n, _change('expired', by: 'system')),
        l10n.g7RouteExpired,
      );
      expect(
        routeChangeOutcomeText(l10n, _change('expired')),
        l10n.g7RouteExpired,
      );
      // The other answers are unchanged.
      expect(
        routeChangeOutcomeText(l10n, _change('accepted', by: 'driver')),
        l10n.g7RouteAccepted,
      );
      expect(
        routeChangeOutcomeText(l10n, _change('refused', by: 'driver')),
        l10n.g7RouteRefused,
      );
      expect(
        routeChangeOutcomeText(l10n, _change('withdrawn', by: 'rider')),
        l10n.g7RouteWithdrawn,
      );
    });
  }
}

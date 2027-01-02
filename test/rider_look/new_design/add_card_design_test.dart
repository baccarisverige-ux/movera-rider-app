// NEW RIDER DESIGN (owner 2027-01-02), sections 2 and 8: Add card, measured
// on his picture 12. Stripe's own field does not draw in a test: the
// stand-in has its frame.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';

import '../../payments/add_card/add_card_fakes.dart';
import '../../payments/add_card/add_card_stand_in.dart';
import '../../ride_selection/real_fonts.dart';
import '../pages/page_look.dart';
import 'design_phone.dart';

final _addCard = LookPage(
  'add_card',
  () => CardSetupPage(
    controller: AddFlow(consentText: null).controller(),
    cardInput: standInCardInput,
  ),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('Add card as the picture', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpDesign(t, _addCard);
    await t.runAsync(
      () => precacheImage(
        const AssetImage(NoMoneyTakenBox.shield),
        t.element(find.byType(NoMoneyTakenBox)),
      ),
    );
    await t.pump();
    await designPicture(t, '12-lagg-till-kort');
    final l10n = L10n.current;
    final top = t.widget<RiderCalmTopPage>(find.byType(RiderCalmTopPage));
    expect(top.title, l10n.addCard);
    // No card drawing, no big title.
    expect(find.byType(RiderStickerIcon), findsNothing);
    final label = t.getRect(find.text(l10n.cardInformation));
    expect(label.left, 20);
    expect(label.center.dy, closeTo(145, 1));
    final field = t.getRect(find.byKey(const ValueKey('add-card-field')));
    expect(field.left, 16);
    expect(field.right, 386);
    expect(field.top, closeTo(162, 1));
    final shield = t.getRect(find.byType(Image).first);
    expect(shield.center.dx, closeTo(42.3, .5));
    expect(shield.center.dy, closeTo(338, 1));
    // No grey box round the two lines.
    expect(
      find.descendant(
        of: find.byType(NoMoneyTakenBox),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    final button = t.getRect(find.byKey(const ValueKey('add-card-submit')));
    expect(button.left, 16);
    expect(button.top, closeTo(471, 1.5));
    expect(button.height, 54);
    debugDefaultTargetPlatformOverride = null;
  });
}

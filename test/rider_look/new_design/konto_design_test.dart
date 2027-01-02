// NEW RIDER DESIGN (owner 2027-01-02), section 2 and 9: the calm top and
// Konto, measured on his picture 13-konto.png and film konto-scroll-line.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/account_security.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

import '../../auth/biometric_sign_in_v0_18_189_test.dart' show World;
import '../../ride_selection/real_fonts.dart';
import '../pages/page_look.dart';
import 'design_phone.dart';

late ProfileController _profile;
late AccountSecurityController _security;
int _home = 0;

Future<void> _live() async {
  DemoFeatures.debugOverride = false;
  BiometricSignIn.instance = World().bio;
  addTearDown(() {
    DemoFeatures.debugOverride = null;
    BiometricSignIn.instance = null;
  });
  FlutterSecureStorage.setMockInitialValues({});
  await AppScope.instance.language.choose('sv');
  _profile = ProfileController(store: ProfileRepository(storageKey: 'konto'));
  await _profile.update(RiderProfileData.defaults().copyWith(name: 'Ada Berg'));
  // As the live server's rider profile: no Security page, no e-mail yet.
  _security = AccountSecurityController(
    built: false,
    repository: AccountSecurityRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.test,
          apiBaseUrl: 'https://api.test.movera.invalid',
        ),
        client: InProcessMockClient(),
      ),
    ),
  )..state = AccountSecurityState.fromRiderProfile(const {});
  _home = 0;
}

final _konto = LookPage(
  'konto',
  // As Home holds it: back on a tab goes Home.
  () => PopScope(
    canPop: false,
    onPopInvokedWithResult: (_, _) => _home++,
    child: AccountHomePage(controller: _profile, securityController: _security),
  ),
  before: _live,
);

double _line(WidgetTester t) =>
    t.widget<Opacity>(find.byKey(RiderCalmTopPage.lineKey)).opacity;

Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(RiderLineRow));

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('Konto as the picture: top, cards, rows, lines', (t) async {
    await pumpDesign(t, _konto);
    await designPicture(t, '13-konto');
    // The top: 117 high, the title in the middle, the arrow and the X.
    final title = t.getRect(find.text('Konto'));
    expect(title.center.dx, closeTo(201, .6));
    expect(title.top, closeTo(77, .1));
    final style = t.widget<Text>(find.text('Konto')).style!;
    expect([style.fontSize, style.fontWeight], [20, FontWeight.w500]);
    expect(t.getRect(find.byKey(RiderCalmTopPage.lineKey)).top, 117);
    expect(_line(t), 0);
    // The cards: 20 from the edges, where the picture has them.
    final cards = find.descendant(
      of: find.byType(RiderSilverCard),
      matching: find.byWidgetPredicate(
        (w) => w is Material && w.borderRadius != null,
      ),
    );
    expect(cards, findsNWidgets(2));
    expect(t.getRect(cards.at(0)), const Rect.fromLTRB(20, 132, 382, 206));
    expect(t.getRect(cards.at(1)).topLeft, const Offset(20, 220));
    // The rows are 54 high; the line starts under the words.
    final rows = find.byType(RiderLineRow);
    expect(rows, findsNWidgets(10));
    for (var i = 0; i < 10; i++) {
      expect(t.getRect(rows.at(i)).height, 54);
    }
    expect(t.getRect(find.text('Integritet')).left, closeTo(76.5, .1));
    final line = t.getRect(
      find.descendant(
        of: _row('Integritet'),
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == RiderLineRow.fineLine,
        ),
      ),
    );
    expect(line.left, closeTo(76.5, .1));
    expect(line.right, 381);
  });

  testWidgets('the line comes only with the scroll, as far as it goes', (
    t,
  ) async {
    await pumpDesign(t, _konto, height: 600);
    expect(_line(t), 0);
    final list = t.state<ScrollableState>(find.byType(Scrollable).first);
    for (final (y, want) in [(7.0, .5), (14.0, 1.0), (72.0, 1.0), (0.0, 0.0)]) {
      list.position.jumpTo(y);
      await t.pump();
      expect(_line(t), closeTo(want, .001), reason: '$y');
    }
    // Pulled down past the start: still no line.
    await t.drag(find.byType(ListView), const Offset(0, 60));
    expect(_line(t), 0);
    await t.pumpAndSettle();
    list.position.jumpTo(72);
    await t.pump();
    await designPicture(t, '13-konto-scrolled');
    // The film konto-scroll-line: 72 points up in .9 s, and back.
    await designFilm(t, 'konto-scroll-line', 54, (at) async {
      list.position.jumpTo(72 * Curves.easeInOutCubic.transform(at));
    });
  });

  testWidgets('the arrow and the X both leave the page', (t) async {
    await pumpDesign(t, _konto);
    await t.tap(find.byTooltip('Tillbaka'));
    await t.pump();
    expect(_home, 1);
    await t.tap(find.byTooltip('Stäng'));
    await t.pump();
    expect(_home, 2);
  });
}

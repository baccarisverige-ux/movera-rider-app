import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_terminal_state_sheet.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/scheduled_rides_sheet.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/account_checkup.dart';
import 'package:movera_rider/features/profile/presentation/refer_and_earn.dart';
import 'package:movera_rider/features/profile/presentation/security.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/biometric_sign_in_v0_18_189_test.dart' show World;
import '../../responsive/responsive_harness.dart';
import 'page_pictures.dart';

/// The end sheets, Scheduled rides, New terms, Account check, Security and
/// Refer & Earn in the rider look (approved 2026-12-24, ov-last.png).
AccountSecurityController _security({bool answers = true}) {
  final client = InProcessMockClient();
  client.accountSecurity
    ..['phone'] = '+46701234567'
    ..['phoneVerifiedAt'] = '2026-01-01T12:00:00.000Z'
    ..['capabilities'] = {
      ...client.accountSecurity['capabilities'] as Map,
      'signOutOtherDevices': true,
    }
    ..['sessions'] = [
      for (final current in [true, false])
        {
          'id': 'session_$current',
          'device': current ? 'This device' : 'Other device',
          'place': 'Stockholm, Sweden',
          'source': 'Movera',
          'current': current,
        },
    ];
  return AccountSecurityController(
    repository: AccountSecurityRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.test,
          apiBaseUrl: 'https://api.test.movera.invalid',
        ),
        client: answers
            ? client
            : MockClient((_) async => http.Response('', 500)),
      ),
    ),
  );
}

Widget _check({bool answers = true}) => pushed(
  () => AccountCheckupPage(
    controller: ProfileController(
      store: ProfileRepository(storageKey: 'last_pages'),
    ),
    securityController: _security(answers: answers),
  ),
);

const _words =
    'We have updated the terms for using the Movera app. Please read them '
    'and accept to continue.';

Widget _terms({bool accepts = true}) => TermsAcceptScreen(
  item: const ContentItem(
    slot: 'terms',
    version: 2,
    title: 'Terms',
    text: {'en': _words},
  ),
  onAccept: () async => accepts,
  onCallSos: () {},
);

Widget _legal() => LegalAcceptScreen(
  texts: const LegalTexts(
    country: 'SE',
    version: 2,
    reaccept: true,
    terms: LegalDocument(title: {'en': 'Terms'}, text: {'en': _words}),
    privacy: LegalDocument(
      title: {'en': 'Privacy policy'},
      text: {'en': '$_words\n\n$_words'},
    ),
  ),
  onAccept: () async => true,
  onCallSos: () {},
);

Widget _end(RideStatus status) => SheetHost(
  (context) => canSearchAgainAfter(status)
      ? showRideEndedSearchAgainSheet(context, status: status)
      : showRideTerminalStateSheet(context, status: status),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => BiometricSignIn.instance = null);

  lookPictures('last_pages', {
    'no_driver_found': const PicturePage(_noDriver),
    'driver_cancelled': PicturePage(() => _end(RideStatus.cancelledByDriver)),
    for (final status in [
      RideStatus.bookingExpired,
      RideStatus.paymentFailed,
      RideStatus.cancelledByAdmin,
      RideStatus.cancelledBySystem,
      RideStatus.noShow,
      RideStatus.tripFailed,
      RideStatus.endedByDriver,
    ])
      'end_${status.name}': PicturePage(() => _end(status), enOnly: true),
    'scheduled_rides': const PicturePage(_scheduled),
    'new_terms': PicturePage(_terms, blueTop: true),
    'new_terms_failed': PicturePage(
      () => _terms(accepts: false),
      act: (tester) =>
          tester.tap(find.byKey(const Key('content-terms-accept'))),
      enOnly: true,
      blueTop: true,
    ),
    'new_terms_legal': const PicturePage(_legal, blueTop: true),
    'account_check': PicturePage(_check, blueTop: true),
    'account_check_unavailable': PicturePage(
      () => _check(answers: false),
      enOnly: true,
      blueTop: true,
    ),
    'security': PicturePage(
      () => pushed(() => SecurityPage(securityController: _security())),
      height: 1080,
      blueTop: true,
    ),
    'security_face_id': PicturePage(
      () {
        BiometricSignIn.instance = World().bio;
        return pushed(() => SecurityPage(securityController: _security()));
      },
      height: 1080,
      enOnly: true,
      blueTop: true,
    ),
    'security_unavailable': PicturePage(
      () => pushed(
        () => SecurityPage(securityController: _security(answers: false)),
      ),
      enOnly: true,
      blueTop: true,
    ),
    'security_scrolled': PicturePage(
      () => pushed(() => SecurityPage(securityController: _security())),
      act: slideUnderTop,
      height: 600,
      enOnly: true,
      blueTop: true,
    ),
    'refer_and_earn': PicturePage(
      () => pushed(() => const ReferAndEarn()),
      blueTop: true,
    ),
  });

  testWidgets('"Learn how it works" opens the info sheet of Rides', (
    tester,
  ) async {
    await pumpMoveraScreen(tester, const RideHistory());
    await frames(tester);
    final link = find.text(L10n.current.learnHow);
    await tester.ensureVisible(link);
    await tester.pump();
    await tester.tap(link);
    await frames(tester);
    expect(find.text(L10n.current.ridesInfoText), findsOneWidget);
    expect(find.text(L10n.current.startContactSupport), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });
}

Widget _scheduled() => const SheetHost(showScheduledRidesSheet);

Widget _noDriver() => const SheetHost(showNoDriverFoundSheet);

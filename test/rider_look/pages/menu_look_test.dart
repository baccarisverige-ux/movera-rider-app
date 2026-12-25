import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import 'page_look.dart';

Future<void> menuRider() async {
  // As the real app: no demo cards.
  DemoFeatures.debugOverride = false;
  addTearDown(() => DemoFeatures.debugOverride = null);
  FlutterSecureStorage.setMockInitialValues({});
  final profile = AppScope.instance.profile;
  await profile.update(profile.profile.copyWith(name: 'Ada Berg'));
}

void main() {
  test('initials: two letters, one, or none', () {
    expect(AccountInitials.of('Ada Berg'), 'AB');
    expect(AccountInitials.of('  ada  maria berg '), 'AB');
    expect(AccountInitials.of('Ada'), 'A');
    expect(AccountInitials.of(' '), '');
  });

  testWidgets('the lines the menu no longer draws are still heard', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpLook(
      tester,
      LookPage('menu', () => const RiderMenuPage(), before: menuRider),
    );
    for (final (title, line) in [
      ('Personal info', 'Name, phone, email, language'),
      ('Terms', 'How Movera rides work'),
      ('Support', 'Start chat'),
    ]) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(title)),
        isSemantics(label: title, hint: line, isButton: true),
      );
    }
    handle.dispose();
  });

  lookTests([
    LookPage(
      'menu',
      () => const RiderMenuPage(),
      before: menuRider,
      sky: RiderSky.menuPage,
      height: 1210,
    ),
  ]);
}

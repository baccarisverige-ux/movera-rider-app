import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ride_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Real-font screenshots of the pay-in-car wallet (white card, owner
/// 2026-12-10 option B) for the owner. Opt-in:
/// `WALLET_SHOTS=test/screenshots/real_font flutter test <this>`; without
/// it every test is skipped, so CI never writes files. Inter stands in for
/// Poppins (not reachable from the build machine).
final String? _dir = Platform.environment['WALLET_SHOTS'];

class _MemWallet extends WalletStore {
  @override
  Future<double> loadBalance() async => 0;

  @override
  Future<void> saveBalance(double value) async {}
}

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  const inter = '/usr/share/fonts/opentype/inter/Inter';
  Future<void> family(String name, String weight) async =>
      (FontLoader(name)..addFont(bytes('$inter-$weight.otf'))).load();
  // GoogleFonts.poppins asks for 'Poppins_<variant>' families.
  await family('Poppins_regular', 'Regular');
  await family('Poppins_400', 'Regular');
  await family('Poppins_500', 'Medium');
  await family('Poppins_600', 'SemiBold');
  await family('Poppins_700', 'Bold');
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    roboto.addFont(bytes('$inter-$w.otf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$flutterRoot/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);
  final shot = GlobalKey();

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await _fonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DemoFeatures.debugOverride = false;
  });
  tearDown(() {
    DemoFeatures.debugOverride = null;
    debugDisableShadows = true;
  });

  Future<void> capture(
    WidgetTester tester,
    int tab,
    String name, {
    bool business = false,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    rideProfileChoice.set(business);
    final wallet = WalletController(store: _MemWallet());
    await wallet.saveBusiness(business);
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(390, 1180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto'),
        home: RepaintBoundary(
          key: shot,
          child: WalletAndPaymentsScreen(
            initialTab: tab,
            flags: payInCar,
            wallet: wallet,
            rideChoice: WalletRideChoice(),
            vouchers: FixtureVoucherRedeemer(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final images = [
      for (final e in find.byType(Image).evaluate())
        ((e.widget as Image).image, e),
    ];
    await tester.runAsync(() async {
      for (final (image, context) in images) {
        await precacheImage(image, context);
      }
    });
    await tester.pumpAndSettle();
    final render =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_dir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
    // The binding checks this before tearDown runs.
    debugDisableShadows = true;
  }

  testWidgets('wallet tab, white card', (tester) async {
    await capture(tester, 0, 'wallet_tab_white_card');
  }, skip: _dir == null);

  testWidgets('payments tab', (tester) async {
    await capture(tester, 1, 'payments_tab');
  }, skip: _dir == null);

  testWidgets('payments tab, ride profile Personal', (tester) async {
    await capture(tester, 1, 'payments_tab_personal');
  }, skip: _dir == null);

  testWidgets('payments tab, ride profile Business', (tester) async {
    await capture(tester, 1, 'payments_tab_business', business: true);
    rideProfileChoice.set(false);
  }, skip: _dir == null);
}

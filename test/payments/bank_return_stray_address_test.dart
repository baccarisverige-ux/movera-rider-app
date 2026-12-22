import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/payments/data/stripe_settings.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A bank can open Movera's address when no bank check waits any more (the
/// app was closed, or the rider came back by hand first). Stripe then says
/// "not mine" and iOS offers the address to Flutter, which would open the
/// first screen a second time on top of itself: an error (the control below).

/// FlutterAppDelegate.handleOpenURL (Flutter 3.47.7): deep links are ON when
/// Info.plist does not say; OFF = Flutter never hears of the address.
bool _deepLinksOn(String infoPlist) =>
    RegExp(
      r'<key>FlutterDeepLinkingEnabled</key>\s*<(true|false)/>',
    ).firstMatch(infoPlist)?.group(1) !=
    'false';

String _infoPlist() => File('ios/Runner/Info.plist').readAsStringSync();

/// What the iPhone engine does with an address no plugin took.
Future<void> _arrives(
  WidgetTester tester,
  String address, {
  required bool deepLinks,
}) async {
  if (deepLinks) {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': address}),
      ),
      (_) {},
    );
  }
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _withApp(WidgetTester tester, Future<void> Function() body) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await tester.pumpWidget(const MoveraApp());
  await tester.pump(const Duration(milliseconds: 50));
  await body();
  RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final address in [stripeReturnUrl, '$stripeReturnScheme://safepay']) {
    testWidgets('$address with nothing waiting leaves the screen', (
      tester,
    ) async {
      await _withApp(tester, () async {
        // The start screen first settles, so only the address can change it.
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        List<Type> tree() => [
          for (final e in tester.allElements) e.widget.runtimeType,
        ];
        final shown = tree();
        await _arrives(tester, address, deepLinks: _deepLinksOn(_infoPlist()));
        expect(tester.takeException(), isNull);
        expect(moveraNavigatorKey.currentState!.canPop(), isFalse);
        expect(find.byType(ErrorWidget), findsNothing);
        expect(tree(), shown);
      });
    });
  }

  testWidgets('control: with deep links on, the address is an error', (
    tester,
  ) async {
    await _withApp(tester, () async {
      await _arrives(tester, stripeReturnUrl, deepLinks: true);
      expect(
        tester.takeException().toString(),
        contains('Duplicate GlobalKey detected'),
      );
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Fable step 5a: on a tab (inside a RiderTabScope) the pages' back arrows
/// go Home instead of popping a route; from the menu they pop as before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Rider look 2026-12-24: the back mark is drawn, not an icon.
  Finder backArrow() => find.byType(RiderBackMark);

  testWidgets('Wallet under a RiderTabScope: back calls goHome, no pop', (
    tester,
  ) async {
    var home = 0;
    final pops = <Route<dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [_Pops(pops)],
        home: RiderTabScope(
          goHome: () => home++,
          child: const WalletAndPaymentsScreen(initialTab: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(backArrow());
    await tester.pumpAndSettle();
    expect(home, 1);
    expect(pops, isEmpty);
    expect(find.byType(WalletAndPaymentsScreen), findsOneWidget);
  });

  testWidgets('Wallet without the scope (menu path): back pops as today', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: const Text('root')),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const WalletAndPaymentsScreen(initialTab: 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(backArrow());
    await tester.pumpAndSettle();
    expect(find.byType(WalletAndPaymentsScreen), findsNothing);
    expect(find.text('root'), findsOneWidget);
  });

  testWidgets('AccountScaffold back under a blocking PopScope runs the '
      'blocker', (tester) async {
    final key = GlobalKey<NavigatorState>();
    var blocked = 0;
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: const Text('root')),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) blocked++;
          },
          child: const AccountScaffold(title: 'Account', child: SizedBox()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(blocked, 1);
    expect(find.byType(AccountScaffold), findsOneWidget);
  });
}

class _Pops extends NavigatorObserver {
  _Pops(this.pops);
  final List<Route<dynamic>> pops;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pops.add(route);
}

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';

/// NAV-5: the swipe moves Home <-> Payment <-> Account. Schedule ride is a
/// booking flow, not a page, so a swipe never lands on it (it was a dead end
/// the rider could not swipe out of, and Account was unreachable). Since
/// step 5 (one still bar) the pages are Home's tab layer: a swipe selects
/// the neighbouring tab (Home's `_tab`), no route is popped.
/// ACTIVITY-TAB (owner 2026-12-08 "Yes, add Activity"): Activity is a page
/// now, so the swipe follows the bar: Home, Payment, Activity, Account
/// (old -> new: Payment left and Account right now land on Activity).
void main() {
  Future<int?> swipe(WidgetTester tester, int tab, Offset by) async {
    final current = ValueNotifier<int>(HomeTabs.home);
    int? selected;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Stack(
            children: [
              HomeTabLayer(
                tab: current,
                onSelect: (t) => selected = t,
                pageFor: (_) => const Scaffold(body: SizedBox.expand()),
              ),
            ],
          ),
        ),
      ),
    );
    current.value = tab;
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(200, 300), by, 1000);
    await tester.pumpAndSettle();
    return selected;
  }

  const left = Offset(-200, 0);
  const right = Offset(200, 0);

  testWidgets('swipe left from Payment selects Activity (one tab, never '
      'Account)', (tester) async {
    expect(await swipe(tester, HomeTabs.payment, left), HomeTabs.activity);
  });

  testWidgets('swipe right from Account goes back to Activity', (tester) async {
    expect(await swipe(tester, HomeTabs.account, right), HomeTabs.activity);
  });

  testWidgets('swipe left from Activity selects Account', (tester) async {
    expect(await swipe(tester, HomeTabs.activity, left), HomeTabs.account);
  });

  testWidgets('swipe right from Activity goes back to Payment (never Home)', (
    tester,
  ) async {
    expect(await swipe(tester, HomeTabs.activity, right), HomeTabs.payment);
  });

  testWidgets('swipe right from Payment goes back to Home', (tester) async {
    expect(await swipe(tester, HomeTabs.payment, right), HomeTabs.home);
  });

  testWidgets('swipe left on Account selects nothing (the end)', (
    tester,
  ) async {
    expect(await swipe(tester, HomeTabs.account, left), isNull);
  });
}

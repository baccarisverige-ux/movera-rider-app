import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rider_look/find_drawing.dart';

void main() {
  // The page reads the rides kept on the phone too, for their receipts.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('fresh notifications feed contains no seeded demo events', () {
    final repository = NotificationsRepository();
    final controller = NotificationsController(store: repository);

    expect(repository.all(), isEmpty);
    expect(controller.feed(), isEmpty);
  });

  testWidgets('notifications screen shows honest empty state', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => const MaterialApp(home: NotificationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notification'), findsOneWidget);
    expect(findDrawing(RiderSticker.bell.asset), findsOneWidget);
    expect(find.text("You're all caught up."), findsOneWidget);
    expect(
      find.text('Receipts and news about your money and account appear here.'),
      findsOneWidget,
    );

    expect(find.text('Driver assigned'), findsNothing);
    expect(find.text('mac is on the way'), findsNothing);
    expect(find.text(r'$10.00 Paid'), findsNothing);
    expect(find.text('2min ago'), findsNothing);
  });
}

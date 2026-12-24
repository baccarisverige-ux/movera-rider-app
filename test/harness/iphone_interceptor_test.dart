import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'iphone_interceptor.dart';

/// The iPhone wrapper is on in every test (flutter_test_config.dart) and its
/// size rule can go red.
void main() {
  Future<List<String>> smaller(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: 200,
            child: PointerInterceptor(child: child),
          ),
        ),
      ),
    );
    final found = [...IPhoneSizes.smaller];
    IPhoneSizes.clear();
    return found;
  }

  testWidgets('a sheet that trusts its place shrinks to nothing: red', (
    tester,
  ) async {
    final found = await smaller(
      tester,
      const Stack(
        children: [
          SizedBox.shrink(),
          Positioned.fill(child: Text('sheet')),
        ],
      ),
    );
    expect(found.single, startsWith('Size(0.0, 0.0)'));
  });

  testWidgets('a sheet that fills its place: green', (tester) async {
    expect(await smaller(tester, const SizedBox.expand()), isEmpty);
  });

  testWidgets('a strip with nothing in it: green, as on Android', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [PointerInterceptor(child: const SizedBox.shrink())],
        ),
      ),
    );
    expect(IPhoneSizes.smaller, isEmpty);
  });
}

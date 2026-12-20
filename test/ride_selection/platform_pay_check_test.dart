import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/application/platform_pay_check.dart';

/// W3 (Fable S1-S4): only the newest check counts; a zone change asks
/// again; a failed zone load resets so the next load asks once more.
void main() {
  test('only the newest check may set the key or the row', () {
    final c = PlatformPayCheck();
    final first = c.start('se-sto');
    final second = c.start('se-sto');
    expect(c.isCurrent(first), isFalse);
    expect(c.isCurrent(second), isTrue);
  });

  test('a zone change asks again; the same zone does not', () {
    final c = PlatformPayCheck();
    expect(c.zoneChanged('se-sto'), isTrue, reason: 'never asked');
    c.start('se-sto');
    expect(c.zoneChanged('se-sto'), isFalse);
    expect(c.zoneChanged('se-got'), isTrue);
    expect(c.zoneId, 'se-sto');
  });

  test('reset drops a running check and asks on the next load', () {
    final c = PlatformPayCheck();
    final g = c.start('se-sto');
    c.reset();
    expect(c.isCurrent(g), isFalse);
    expect(c.zoneChanged('se-sto'), isTrue);
  });
}

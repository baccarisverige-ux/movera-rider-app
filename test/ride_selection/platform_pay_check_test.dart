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

  test('F1: ready only when finished, for that zone, and ready', () {
    final c = PlatformPayCheck();
    final g = c.start('Z001');
    expect(c.readyFor('Z001'), isFalse, reason: 'not finished');
    c.finish(g, true);
    expect(c.readyFor('Z001'), isTrue);
    expect(c.readyFor('Z002'), isFalse, reason: 'another zone');
    final g2 = c.start('Z001');
    c.finish(g, true);
    expect(c.readyFor('Z001'), isFalse, reason: 'an older check');
    c.finish(g2, false);
    expect(c.readyFor('Z001'), isFalse, reason: 'said not ready');
  });

  test('F1: no check sets Stripe\'s key while the sheet is open', () {
    final c = PlatformPayCheck();
    final g = c.start('Z001');
    c.sheetOpen = true;
    expect(c.mayConfigureStripe(g), isFalse);
    c.sheetOpen = false;
    expect(c.mayConfigureStripe(g), isTrue);
  });

  test('pay at search (owner 2026-12-20): a zone found ready before the '
      'Searching look stays ready while its sheet is open', () {
    final c = PlatformPayCheck();
    final g = c.start('Z001');
    c.finish(g, true);
    c.sheetOpen = true;
    expect(c.readyFor('Z001'), isTrue, reason: 'no second ask, no flicker');
    expect(c.mayConfigureStripe(g), isFalse);
    c.sheetOpen = false;
    expect(c.readyFor('Z001'), isTrue);
  });
}

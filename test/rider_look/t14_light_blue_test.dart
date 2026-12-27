// T14 (owner 2026-12-27, "All blue in app that left make it so light", and
// "Ok all screen that left not approved make the blue so light ok"): the
// light blue at the top of pages, sheets and the menu page is 75 % closer to
// white. The blue of buttons, links, checks and lines stays.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

void main() {
  test('the light blue tints are almost white', () {
    expect(RiderLook.sky, const Color(0xFFFCFEFF)); // was F4F9FF
    expect(RiderLook.sheetTopSky, const Color(0xFFFCFDFF)); // was F1F7FF
    expect(RiderLook.menuSky, const Color(0xFFF9FCFF)); // was E6F1FE
    expect(RiderLook.menuSkyEnd, const Color(0xFFFDFEFF)); // was F6FAFF
  });

  test('the blue of buttons, links, checks and lines stays', () {
    expect(RiderLook.blue, const Color(0xFF5AB2FF));
    expect(RiderLook.blueText, const Color(0xFF1F6FD6));
    expect(RiderLook.blueTextOnGrey, const Color(0xFF1B67C9));
    expect(RiderLook.blueFill, const Color(0xFFE3F0FE));
    expect(RiderLook.blueButton, const Color(0xFF058CFF));
    // Home's own sheet: plain white since the owner's clean page of
    // 2026-12-27 (claude/a2-rider-design), not part of T14.
    expect(RiderLook.homeSheetTopSky, Colors.white);
    expect(RiderLook.homeSheetSky, Colors.white);
  });
}

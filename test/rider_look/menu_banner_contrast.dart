import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// textContrastGuideline for the menu page, minus one node: the banner's
/// button (owner 2026-12-27, plan B), its words white on #5056E8 at 24.5 px
/// of the owner's 1206 px picture (8.2 pt on a 402 pt phone).
///
/// Flutter's check reads the screen at 1 pixel per point (it scales its
/// picture by 1 / devicePixelRatio), and at 1 pixel per point an 8 pt word
/// has almost no fully white pixel, so it compares a white-blue blend
/// (2.5 : 1). The real colours give 5.47 : 1. That contrast is proved in
/// test/rider_look/pages/menu_banner_words_test.dart on the words' own
/// pixels at 3 pixels per point, as an iPhone paints them. Matched by that
/// label only, on the menu page only; every other text is checked as before.
///
/// Owner 2027-01-02 (new rider design): the banner and its button are gone
/// from the menu, so nothing is skipped there any more.
class MenuContrastGuideline extends MinimumTextContrastGuideline {
  const MenuContrastGuideline();

  @override
  bool shouldSkipNode(SemanticsData data) =>
      data.label == L10n.current.scheduleARide || super.shouldSkipNode(data);
}

const menuContrastGuideline = MenuContrastGuideline();

import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';

/// A page inside Account, Safety or Help in the Account style (owner,
/// 2026-12-24): the fixed top, and the page's own approved content on a
/// white list that slides under it.
class RiderInsidePage extends StatelessWidget {
  const RiderInsidePage({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.trailing,
    this.close = false,
    this.showBack = true,
    this.onBack,
    this.side = 20,
    this.room = 20,
  });

  final String title;
  final List<Widget> children;

  /// Stays under the list. At the largest text it keeps at most 45 % of a
  /// small phone and scrolls inside it (3B job 3).
  final Widget? footer;
  final Widget? trailing;
  final bool close;
  final bool showBack;

  /// Leaves the page when null.
  final VoidCallback? onBack;

  /// At the left and right of the list.
  final double side;

  /// Between the top and the first thing on the page.
  final double room;

  @override
  Widget build(BuildContext context) {
    final below = footer;
    final home = MediaQuery.paddingOf(context).bottom;
    final list = ListView(
      padding: EdgeInsets.only(
        left: side,
        right: side,
        top: RiderFixedTopPage.over(context) + room,
        bottom: below == null ? home + 28 : 12,
      ),
      children: children,
    );
    return RiderFixedTopPage(
      title: title,
      backLabel: close ? context.l10n.close : context.l10n.back,
      close: close,
      showBack: showBack,
      onBack: onBack ?? () => Navigator.pop(context),
      trailing: trailing,
      child: below == null
          ? list
          : Column(
              children: [
                Expanded(child: list),
                HeightShare(
                  share: 0.45,
                  child: SafeArea(top: false, child: below),
                ),
              ],
            ),
    );
  }
}

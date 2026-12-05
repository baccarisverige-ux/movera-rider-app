import 'package:flutter/widgets.dart';

/// Fable step 5 (owner 2026-12-04, one still bar): marks a page shown as a
/// tab in Home's tab layer. Its back arrow goes Home ([goHome]) instead of
/// popping a route; the same page opened from the menu has no scope and
/// pops as before.
class RiderTabScope extends InheritedWidget {
  const RiderTabScope({super.key, required this.goHome, required super.child});

  final VoidCallback goHome;

  static RiderTabScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RiderTabScope>();

  @override
  bool updateShouldNotify(RiderTabScope oldWidget) =>
      goHome != oldWidget.goHome;
}

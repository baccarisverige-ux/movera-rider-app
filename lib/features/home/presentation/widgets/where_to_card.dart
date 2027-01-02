import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/short_address.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The "Where to? / Later" box on Home (owner, "New rider design"): white
/// with the silver edge, and the red calendar with "Later" on it at the
/// right.
class WhereToCard extends StatelessWidget {
  const WhereToCard({
    super.key,
    required this.destinationAddress,
    required this.onDestinationTap,
    required this.onOpenSchedule,
    this.whereToKey = const ValueKey('home-where-to'),
    this.laterKey = const ValueKey('home-schedule-later'),
    this.laterLabel,
  });

  /// The menu shows the same box with its own keys and its own words for a
  /// screen reader.
  final Key whereToKey;
  final Key laterKey;
  final String? laterLabel;

  static const Color fill = Colors.white;

  /// The corners and the height, in design points.
  static const double corner = 19.5;
  static const double heightDesign = 60;

  final String? destinationAddress;
  final VoidCallback onDestinationTap;
  final VoidCallback onOpenSchedule;

  /// From this text size (the app's large text) the words may take more
  /// lines; the box always grows with them.
  static const double largeTextFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final large = MediaQuery.textScalerOf(context).scale(1) >= largeTextFrom;
    final short = destinationAddress == null
        ? context.l10n.whereTo
        : shortAddress(destinationAddress, maxLength: 28);
    return SizedBox(
      width: double.infinity,
      child: SilverBox(
        radius: s(corner),
        stops: SilverEdge.box,
        shadows: const [
          BoxShadow(
            color: Color(0x0A1E222C),
            offset: Offset(0, 8),
            blurRadius: 24,
          ),
          BoxShadow(
            color: Color(0x0A1E222C),
            offset: Offset(0, 1),
            blurRadius: 3,
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: s(heightDesign)),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: InkWell(
                      key: whereToKey,
                      onTap: onDestinationTap,
                      borderRadius: BorderRadius.circular(s(corner)),
                      child: Semantics(
                        button: true,
                        excludeSemantics: true,
                        label: destinationAddress == null
                            ? context.l10n.whereTo
                            : context.l10n.destinationLabel(short),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            s(18.8),
                            large ? s(8) : 0,
                            0,
                            large ? s(8) : 0,
                          ),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: s(20.8),
                                child: const CustomPaint(
                                  painter: _SearchPainter(),
                                ),
                              ),
                              SizedBox(width: s(10.7)),
                              Expanded(
                                child: Text(
                                  short,
                                  maxLines: large ? 4 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: HomeDesign.text(
                                    destinationAddress == null ? 16.5 : 14,
                                    weight: fwNormal,
                                    color: HomeDesign.icon,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    key: laterKey,
                    onTap: onOpenSchedule,
                    borderRadius: BorderRadius.circular(s(corner)),
                    child: Semantics(
                      button: true,
                      excludeSemantics: true,
                      label: laterLabel ?? context.l10n.scheduleForLater,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(s(14), 0, s(18), s(1)),
                          child: Center(
                            widthFactor: 1,
                            child: HomeCalendar(
                              size: s(31),
                              word: context.l10n.later,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The magnifier, thin and grey (a drawing of 18.5 units).
class _SearchPainter extends CustomPainter {
  const _SearchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 18.5);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = HomeDesign.icon;
    canvas
      ..drawCircle(const Offset(8.7, 8.7), 7.6, p)
      ..drawLine(const Offset(14, 14), const Offset(17.1, 17.1), p);
  }

  @override
  bool shouldRepaint(_SearchPainter oldDelegate) => false;
}

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The calm top of Account, Payment, Wallet, Rides, Pay in car and Add card
/// (owner 2027-01-02, NEW-RIDER-DESIGN section 2): the arrow at the left,
/// the title in the middle and an X at the right, all on white. No shadow
/// and no line at rest; a thin grey line comes only when the page is
/// scrolled, as far as it is scrolled (film konto-scroll-line).
///
/// [child] starts at the very top of the screen: give its list
/// `EdgeInsets.only(top: RiderCalmTopPage.over(context))`.
class RiderCalmTopPage extends StatefulWidget {
  const RiderCalmTopPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.child,
    this.onClose,
    this.backKey,
    this.trailing,
    this.list = 0,
    this.footer,
  });

  final String title;
  final VoidCallback onBack;

  /// The X; null: it does what the arrow does.
  final VoidCallback? onClose;
  final Key? backKey;

  /// A button kept beside the X (Rides: the info button).
  final Widget? trailing;

  /// Which list [child] shows (the tab), where it has more than one: each
  /// keeps its own place, so each has its own line.
  final Object list;

  /// The Scaffold's bottomNavigationBar, for a page that has one.
  final Widget? footer;
  final Widget child;

  /// Under the phone's own bar: 117 points in all on an iPhone with a bar
  /// of 59.
  static const height = 58.0;

  static const lineColor = Color(0xFFC6CAD1);

  /// The line is there in full when the page is scrolled this far.
  static const lineFull = 14.0;

  static const lineKey = ValueKey('rider-calm-top-line');
  static const closeKey = ValueKey('rider-calm-top-close');

  /// The height of the top, with the phone's own bar.
  static double over(BuildContext context) =>
      MediaQuery.paddingOf(context).top + height;

  static final titleStyle = moveraFont(
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w500,
    letterSpacing: -.1,
    color: RiderLook.ink,
  );

  @override
  State<RiderCalmTopPage> createState() => _RiderCalmTopPageState();
}

class _RiderCalmTopPageState extends State<RiderCalmTopPage> {
  final _lines = <Object, double>{};

  double get _line => _lines[widget.list] ?? 0;

  bool _scrolled(ScrollMetrics metrics, int depth) {
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    final line = (metrics.extentBefore / RiderCalmTopPage.lineFull)
        .clamp(0.0, 1.0)
        .toDouble();
    if (line != _line) setState(() => _lines[widget.list] = line);
    return false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    bottomNavigationBar: widget.footer,
    body: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            container: true,
            explicitChildNodes: true,
            sortKey: const OrdinalSortKey(1),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) => _scrolled(n.metrics, n.depth),
              child: widget.child,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Heard first, though it is painted over the page.
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(0),
              child: _top(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _top(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    final back = context.l10n.back, close = context.l10n.close;
    final beside = widget.trailing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: EdgeInsets.only(top: inset),
            child: SizedBox(
              height: RiderCalmTopPage.height,
              child: Material(
                type: MaterialType.transparency,
                // One line high: its text is held at 2.0.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 2,
                  // The arrow and the X stand 2 points under the middle.
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: NavigationToolbar(
                      middleSpacing: 2,
                      leading: Align(
                        widthFactor: 1,
                        child: _button(
                          key: widget.backKey,
                          label: back,
                          onTap: widget.onBack,
                          mark: const _CalmMark.back(),
                        ),
                      ),
                      middle: Semantics(
                        header: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            style: RiderCalmTopPage.titleStyle,
                          ),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ?beside,
                          _button(
                            key: RiderCalmTopPage.closeKey,
                            label: close,
                            onTap: widget.onClose ?? widget.onBack,
                            mark: const _CalmMark.close(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Under the top's own 117 points, over the page.
        IgnorePointer(
          child: Opacity(
            key: RiderCalmTopPage.lineKey,
            opacity: _line,
            child: const ColoredBox(
              color: RiderCalmTopPage.lineColor,
              child: SizedBox(height: 1, width: double.infinity),
            ),
          ),
        ),
      ],
    );
  }

  static Widget _button({
    required Key? key,
    required String label,
    required VoidCallback onTap,
    required Widget mark,
  }) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: IconButton(
      key: key,
      onPressed: onTap,
      icon: Semantics(label: label, child: mark),
    ),
  );
}

/// The arrow (17 points from the left edge) and the X (17 from the right) of
/// the top, each drawn in a button of 48.
class _CalmMark extends StatelessWidget {
  const _CalmMark.back() : _back = true;
  const _CalmMark.close() : _back = false;

  final bool _back;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(
      start: _back ? 2 : 0,
      end: _back ? 0 : 2,
    ),
    child: CustomPaint(
      size: const Size(16, 20),
      painter: _CalmMarkPainter(_back),
    ),
  );
}

class _CalmMarkPainter extends CustomPainter {
  const _CalmMarkPainter(this.back);

  final bool back;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = RiderLook.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (back) {
      path
        ..moveTo(11, 3)
        ..lineTo(4, 10)
        ..lineTo(11, 17);
    } else {
      path
        ..moveTo(1.5, 3.5)
        ..lineTo(14.5, 16.5)
        ..moveTo(14.5, 3.5)
        ..lineTo(1.5, 16.5);
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(_CalmMarkPainter old) => old.back != back;
}

/// A white card with a thin silver edge and almost no shadow (owner
/// 2027-01-02: Account).
class RiderSilverCard extends StatelessWidget {
  const RiderSilverCard({super.key, required this.child});

  final Widget child;

  static const radius = 14.0;
  static const side = 20.0;
  static const edge = Color(0xFFF1F1F2);

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: side),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0F14161E),
          blurRadius: 1.7,
          offset: Offset(0, .7),
        ),
      ],
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: edge),
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(1), child: child),
    ),
  );
}

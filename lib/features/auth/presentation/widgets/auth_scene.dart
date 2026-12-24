import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';
import 'package:movera_rider/features/auth/presentation/widgets/movera_wordmark.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The white 3D city with the big pin, one view per sign-in page (approved
/// picture ov-login3D.png, 2026-12-24).
///
/// The numbers are points of that picture, 402 wide, from the screen's top.
enum AuthCity {
  first('first', height: 421, pinTop: 243, pinTip: 357),
  code('code', height: 553, pinTop: 278, pinTip: 414),
  addPhone('add_phone', height: 577, pinTop: 300, pinTip: 431, imageTop: 22),
  name('name', height: 529, pinTop: 286, pinTip: 424, imageTop: 8);

  const AuthCity(
    this._file, {
    required this.height,
    required this.pinTop,
    required this.pinTip,
    this.imageTop = 0,
  });

  final String _file;

  /// How high the picture's top part is: the card begins there.
  final double height;
  final double pinTop;
  final double pinTip;
  final double imageTop;

  static const width = 402.0;

  /// The least air between the words above and the pin.
  static const gap = 12.0;

  /// The blue ball of the first page's pin, where the balloon starts.
  static const ball = Offset(201.5, 288.5);
  static const ballRadius = 12.0;

  ImageProvider get image => AssetImage('assets/images/login/city_$_file.jpg');

  /// The page that follows, whose view is read ahead so it is there at once.
  AuthCity? get next => switch (this) {
    first || addPhone => code,
    code => name,
    name => null,
  };

  /// Where the picture's own (0, 0) lies in a scene of [size]: the picture
  /// is as wide as the screen and stands on the card. Where that would push
  /// the pin up behind the words, it stays under them and the card covers
  /// the street instead.
  Offset origin(Size size) {
    final scale = size.width / width;
    return Offset(
      0,
      math.max(size.height - height * scale, gap - pinTop * scale),
    );
  }

  Offset toLocal(Size size, Offset point) =>
      origin(size) + point * (size.width / width);

  /// Whether a scene of [size] shows the pin down to its tip.
  bool showsPin(Size size) =>
      toLocal(size, Offset(0, pinTip)).dy <= size.height + 0.5;
}

/// The free place between the words and the card. The city is drawn from
/// here up behind the words, and fades to the white of the card below.
/// Only decoration: a screen reader does not hear it.
class AuthScene extends StatefulWidget {
  const AuthScene({super.key, required this.city});

  final AuthCity city;

  static const fade = 44.0;

  @override
  State<AuthScene> createState() => _AuthSceneState();
}

class _AuthSceneState extends State<AuthScene> {
  bool _readAhead = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.city.next;
    if (_readAhead || next == null) return;
    _readAhead = true;
    // Only a head start: the next page reads it again when this fails.
    unawaited(precacheImage(next.image, context, onError: (_, _) {}));
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        // Not a LayoutBuilder: the page asks for the card's height first.
        CustomSingleChildLayout(
          delegate: _CityPlace(widget.city),
          child: Image(
            image: widget.city.image,
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: AuthScene.fade,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00FFFFFF), Colors.white],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CityPlace extends SingleChildLayoutDelegate {
  const _CityPlace(this.city);

  final AuthCity city;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      city.toLocal(size, Offset(0, city.imageTop));

  @override
  bool shouldRelayout(_CityPlace old) => old.city != city;
}

/// The blue balloon of [radius] at [centre]: round with a black outline, a
/// small tail below it and a shine, all fading with [body] (1 full, 0 the
/// plain dot of the wordmark), and a short string fading with [string].
void paintMoveraBalloon(
  Canvas canvas,
  Offset centre,
  double radius, {
  double string = 0,
  double body = 1,
}) {
  final width = radius / 6;
  Paint outline(double w) => Paint()
    ..color = RiderLook.ink.withValues(alpha: body)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round;
  if (string > 0) {
    canvas.drawLine(
      centre + Offset(0, radius),
      centre + Offset(radius * 0.25, radius * 2.6),
      Paint()
        ..color = AuthColors.ink.withValues(alpha: string)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
  }
  if (body > 0) {
    final tail = radius * 0.32 * body;
    final path = Path()
      ..moveTo(centre.dx, centre.dy + radius * 0.98)
      ..relativeLineTo(-tail, tail)
      ..relativeLineTo(tail * 2, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = RiderLook.blueText);
    canvas.drawPath(path, outline(width * 0.75));
  }
  canvas.drawCircle(
    centre,
    radius,
    Paint()..color = Color.lerp(MoveraPin.dotColor, RiderLook.blue, body)!,
  );
  if (body > 0) {
    canvas.drawCircle(centre, radius - width / 2, outline(width));
    canvas.drawCircle(
      centre + Offset(-radius * 0.32, -radius * 0.36),
      radius * 0.24,
      Paint()..color = const Color(0xFFE4F3FF).withValues(alpha: body),
    );
  }
}

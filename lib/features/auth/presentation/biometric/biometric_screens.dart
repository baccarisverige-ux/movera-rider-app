import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/auth/presentation/auth_navigation.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';

/// Contract v0.18.189 (`contract.json#biometricSignIn.apps`; owner
/// 2026-11-29 "Build now", mockups v5 + flow video "Yes, build"): the opt-in
/// sheet after an SMS sign-in, the unlock screen behind the phone's own scan,
/// the fallback, and the settings switch. In the rider look since 2026-12-24.

const _ink = Color(0xFF000000);

// v0.18.195 (owner 2026-12-02): the rider sign-in's own colours.
const _riderInk = Color(0xFF111214);
const _riderBlue = RiderLook.blueText;
const _riderGrey = Color(0xFF5C656C);

/// A web page has no Face ID or fingerprint ([BiometricSignIn.method] is null
/// and [BiometricSignIn.isOn] is false there), so none of these screens can
/// show. The constant in front of them keeps them out of the web's main file.
const bool _phoneApp = !kIsWeb;

/// The blue behind the top of the full Face ID pages.
const _sky = RiderSky.page;

Future<void> _riderEnter(BuildContext context) async => enterMoveraApp(context);

/// The phone's method in the rider's language (`methodNames`).
String biometricMethodName(BiometricMethod? method) => switch (method) {
  BiometricMethod.faceId => 'Face ID',
  BiometricMethod.touchId => 'Touch ID',
  BiometricMethod.fingerprint => L10n.current.bioMethodFingerprint,
  BiometricMethod.faceUnlock => L10n.current.bioMethodFaceUnlock,
  _ => L10n.current.bioMethodBiometrics,
};

TextStyle _title() => const TextStyle(
  color: _ink,
  fontSize: 22,
  fontWeight: FontWeight.w500,
  letterSpacing: -0.2,
  height: 1.25,
);
TextStyle _body() => const TextStyle(
  color: _riderGrey,
  fontSize: 15,
  fontWeight: FontWeight.w400,
  height: 1.4,
);

/// The Face ID glyph (four thin corner brackets, eyes, nose, smile); a
/// fingerprint for a phone that signs in with a finger.
class BiometricGlyph extends StatelessWidget {
  const BiometricGlyph({
    super.key,
    this.method,
    this.size = 110,
    this.color = _ink,
    this.stroke = 1.6,
  }) : _look = false;

  /// The rider look: black corners on light grey, a blue face.
  const BiometricGlyph.look({super.key, this.method, this.size = 110})
    : color = _riderBlue,
      stroke = 0,
      _look = true;

  final BiometricMethod? method;
  final double size;
  final Color color;

  /// The face's line on a 96 wide field; a small row icon needs more.
  final double stroke;
  final bool _look;

  @override
  Widget build(BuildContext context) {
    if (method == BiometricMethod.touchId ||
        method == BiometricMethod.fingerprint) {
      return Icon(Icons.fingerprint, size: size, color: color, weight: 200);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _look
          ? const _FaceIdLookPainter()
          : _FaceIdPainter(color, stroke),
    );
  }
}

class _FaceIdPainter extends CustomPainter {
  _FaceIdPainter(this.color, this.stroke);
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 96;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Offset p(double x, double y) => Offset(x * s, y * s);
    final r = Radius.circular(10 * s);
    // Corners.
    canvas.drawPath(
      Path()
        ..moveTo(4 * s, 26 * s)
        ..lineTo(4 * s, 14 * s)
        ..arcToPoint(p(14, 4), radius: r)
        ..lineTo(26 * s, 4 * s),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(70 * s, 4 * s)
        ..lineTo(82 * s, 4 * s)
        ..arcToPoint(p(92, 14), radius: r)
        ..lineTo(92 * s, 26 * s),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(92 * s, 70 * s)
        ..lineTo(92 * s, 82 * s)
        ..arcToPoint(p(82, 92), radius: r)
        ..lineTo(70 * s, 92 * s),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(26 * s, 92 * s)
        ..lineTo(14 * s, 92 * s)
        ..arcToPoint(p(4, 82), radius: r)
        ..lineTo(4 * s, 70 * s),
      paint,
    );
    // Eyes, nose, smile.
    canvas.drawLine(p(32, 34), p(32, 42), paint);
    canvas.drawLine(p(64, 34), p(64, 42), paint);
    canvas.drawPath(
      Path()
        ..moveTo(49 * s, 34 * s)
        ..lineTo(49 * s, 54 * s)
        ..arcToPoint(p(46, 57), radius: Radius.circular(3 * s))
        ..lineTo(43 * s, 57 * s),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(34 * s, 68 * s)
        ..quadraticBezierTo(48 * s, 78 * s, 62 * s, 68 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(_FaceIdPainter old) =>
      old.color != color || old.stroke != stroke;
}

/// The approved drawing, on a 72 x 72 field.
class _FaceIdLookPainter extends CustomPainter {
  const _FaceIdLookPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 72);
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(3, 3, 66, 66),
      const Radius.circular(11),
    );
    canvas.drawRRect(tile, Paint()..color = RiderLook.card);
    Paint line(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // One corner, turned a quarter three times.
    final corner = Path()
      ..moveTo(3, 20)
      ..lineTo(3, 14)
      ..arcToPoint(const Offset(14, 3), radius: const Radius.circular(11))
      ..lineTo(20, 3);
    canvas.save();
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(corner, line(RiderLook.ink));
      canvas
        ..translate(72, 0)
        ..rotate(math.pi / 2);
    }
    canvas.restore();
    canvas.drawPath(
      Path()
        ..moveTo(24, 26)
        ..relativeLineTo(0, 6)
        ..moveTo(48, 26)
        ..relativeLineTo(0, 6)
        ..moveTo(37, 26)
        ..relativeLineTo(0, 13)
        ..relativeLineTo(-4, 0)
        ..moveTo(25, 48)
        ..relativeCubicTo(6, 6, 16, 6, 22, 0),
      line(_riderBlue),
    );
  }

  @override
  bool shouldRepaint(_FaceIdLookPainter old) => false;
}

class _BlackButton extends StatelessWidget {
  const _BlackButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ButtonMinHeight(
    width: double.infinity,
    height: 48,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: RiderLook.ink,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        // The app's own face (labelLarge), smaller and lighter (v5).
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Text(label),
    ),
  );
}

/// The one layout of every screen here: glyph, title, line; button, link.
class _BiometricPage extends StatelessWidget {
  const _BiometricPage({
    required this.method,
    required this.title,
    required this.body,
    this.button,
  });

  final BiometricMethod? method;
  final String title;
  final String body;
  final Widget? button;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: RiderBlueTop(
      sky: _sky,
      coverStatusBar: false,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(
            children: [
              const Spacer(flex: 3),
              BiometricGlyph.look(method: method),
              const SizedBox(height: 36),
              Text(title, textAlign: TextAlign.center, style: _title()),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: _body()),
              const Spacer(flex: 5),
              // The same place for the glyph on every screen, with or without
              // the buttons (behind the system prompt there are none).
              SizedBox(
                height: 104,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [?button],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// After the first SMS sign-in on this phone (at most 2 offers per phone):
/// the Face ID choice screen (owner 2026-12-02 "Yes, build this",
/// [showBiometricChoice]). Never on app start.
Future<void> offerBiometricSignIn(
  BuildContext context, {
  BiometricSignIn? service,
  String? phone,
  bool limited = false,
}) async {
  final bio = service ?? BiometricSignIn.instance;
  if (bio == null) return;
  // A shared phone: another account's Face ID never stays after this sign-in.
  await bio.afterSmsSignIn();
  // v0.18.195 (`apps.quickSignIn`): the masked number for "Välkommen tillbaka".
  if (phone != null) await bio.rememberPhone(phone);
  // Job 19, F2: a blocked rider's sign-in enrols no Face ID.
  if (limited) return;
  if (!await bio.shouldOffer()) return;
  // v0.18.195 (`setting.askScreen`): the admin can turn the screen off.
  if (!await bio.reportStatus()) return;
  await bio.offered();
  if (!context.mounted) return;
  await showBiometricChoice(context, bio);
}

/// What the choice screen answered.
enum BiometricChoice { use, never, later }

/// v0.18.195 (owner 2026-12-02 "Yes, build this", mockup
/// plan/screens-2026-12-02/face-id/mockup-faceid-choice-style.png,
/// `contract.json#biometricSignIn.apps.choice`): the full Face ID screen in
/// the Movera design. "Använd Face ID": the system's own scan, then enrol.
/// "Använd inte Face ID": never asked again (the settings switch can still
/// turn it on). "Ställ in senare i Inställningar" or "Tillbaka": asked once
/// more after askAgainDays, then never (owner 2026-12-02 answer 3).
Future<void> showBiometricChoice(
  BuildContext context,
  BiometricSignIn bio,
) async {
  if (_phoneApp) await _showBiometricChoice(context, bio);
}

Future<void> _showBiometricChoice(
  BuildContext context,
  BiometricSignIn bio,
) async {
  final method = await bio.method();
  if (!context.mounted) return;
  final choice = await Navigator.of(context).push<BiometricChoice>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => BiometricChoiceScreen(
        method: method,
        onUse: () => bio.enable(reason: L10n.current.bioEnableReason),
      ),
    ),
  );
  switch (choice) {
    case BiometricChoice.use:
      // Turned on by the screen itself (the success flow).
      break;
    case BiometricChoice.never:
      await bio.neverAsk();
      // The server learns it, so the one-time push never goes to this person.
      unawaited(bio.reportStatus());
    case BiometricChoice.later:
    case null:
      await bio.later();
      unawaited(bio.reportStatus());
  }
}

TextStyle _choiceFont(
  double size,
  FontWeight weight,
  Color color, {
  double? height,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
);

class BiometricChoiceScreen extends StatefulWidget {
  const BiometricChoiceScreen({super.key, required this.method, this.onUse});
  final BiometricMethod? method;

  /// "Använd Face ID": the system scan and enrol; true when it is on. With
  /// it the screen shows the success flow itself (owner 2026-12-02).
  final Future<bool> Function()? onUse;

  @override
  State<BiometricChoiceScreen> createState() => _BiometricChoiceScreenState();
}

class _BiometricChoiceScreenState extends State<BiometricChoiceScreen> {
  BiometricMethod? get method => widget.method;

  /// The system scan runs: the big glyph is faded out (its space kept).
  bool _scanning = false;

  /// The scan worked: "Klart!" in place of the glyph for about 1.5 s.
  bool _done = false;

  /// Owner 2026-12-02 "Yes, build this" (video-faceid-success-text.mp4, the
  /// glyph fully gone per the correction): fade out in 300 ms while the
  /// system scan runs (iOS draws its own in the Dynamic Island); success:
  /// "Klart!" + the blue line, 1.5 s, then on; cancel or failure: back.
  Future<void> _use() async {
    final onUse = widget.onUse;
    if (onUse == null) {
      Navigator.of(context).pop(BiometricChoice.use);
      return;
    }
    if (_scanning || _done) return;
    setState(() => _scanning = true);
    final ok = await onUse();
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _done = ok;
    });
    if (!ok) return;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (mounted) Navigator.of(context).pop(BiometricChoice.use);
  }

  Widget _glyphArea(bool face) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 72),
    child: _done
        ? Column(
            key: const ValueKey('bio-choice-done'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                L10n.current.bioDoneTitle,
                textAlign: TextAlign.center,
                style: _choiceFont(
                  25,
                  FontWeight.w700,
                  const Color(0xFF111111),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                face
                    ? L10n.current.bioDoneBodyFace
                    : L10n.current.bioDoneBodyFinger,
                textAlign: TextAlign.center,
                style: _choiceFont(15, FontWeight.w500, _riderInk),
              ),
            ],
          )
        : Center(
            child: AnimatedOpacity(
              key: const ValueKey('bio-choice-glyph'),
              opacity: _scanning ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: BiometricGlyph.look(method: method, size: 72),
            ),
          ),
  );

  void _privacy(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(
        L10n.current.bioChoicePrivacyLink(biometricMethodName(method)),
        style: _choiceFont(17, FontWeight.w600, _riderInk),
      ),
      content: Text(
        L10n.current.bioPrivacyText,
        key: const ValueKey('bio-choice-privacy-text'),
        style: _choiceFont(15, FontWeight.w400, _riderGrey, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            L10n.current.bioChoiceBack,
            style: _choiceFont(15, FontWeight.w600, _riderBlue),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final name = biometricMethodName(method);
    final face = method == null || method!.isFace;
    return Scaffold(
      key: const ValueKey('bio-choice'),
      backgroundColor: Colors.white,
      body: RiderBlueTop(
        sky: _sky,
        coverStatusBar: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const ValueKey('bio-choice-back'),
                    onPressed: () =>
                        Navigator.of(context).pop(BiometricChoice.later),
                    style: TextButton.styleFrom(
                      foregroundColor: _riderBlue,
                      padding: EdgeInsets.zero,
                    ),
                    child: Text(
                      '‹ ${L10n.current.bioChoiceBack}',
                      style: _choiceFont(16, FontWeight.w500, _riderBlue),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 36),
                        _glyphArea(face),
                        const SizedBox(height: 22),
                        Text(
                          L10n.current.bioQuickButton(name),
                          textAlign: TextAlign.center,
                          style: _choiceFont(25, FontWeight.w600, _riderInk),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          face
                              ? L10n.current.bioChoiceBodyFace
                              : L10n.current.bioChoiceBodyFinger,
                          textAlign: TextAlign.center,
                          style: _choiceFont(
                            15,
                            FontWeight.w400,
                            _riderGrey,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Center(
                          child: TextButton(
                            key: const ValueKey('bio-choice-privacy'),
                            onPressed: () => _privacy(context),
                            style: TextButton.styleFrom(
                              foregroundColor: _riderBlue,
                            ),
                            child: Text(
                              L10n.current.bioChoicePrivacyLink(name),
                              style: _choiceFont(
                                15,
                                FontWeight.w400,
                                _riderBlue,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _ChoiceCard(
                          key: const ValueKey('bio-choice-use'),
                          leading: BiometricGlyph.look(
                            method: method,
                            size: 30,
                          ),
                          title: L10n.current.bioChoiceUseTitle(name),
                          line: L10n.current.bioOptInBody,
                          onTap: _use,
                        ),
                        const SizedBox(height: 12),
                        _ChoiceCard(
                          key: const ValueKey('bio-choice-no'),
                          leading: const _CrossedGlyph(size: 30),
                          title: L10n.current.bioChoiceNoTitle(name),
                          line: L10n.current.bioChoiceNoLine,
                          onTap: () =>
                              Navigator.of(context).pop(BiometricChoice.never),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    key: const ValueKey('bio-choice-later'),
                    onPressed: () =>
                        Navigator.of(context).pop(BiometricChoice.later),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF111111),
                    ),
                    child: Text(
                      L10n.current.bioChoiceLater,
                      style: _choiceFont(
                        16,
                        FontWeight.w500,
                        const Color(0xFF111111),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.leading,
    required this.title,
    required this.line,
    required this.onTap,
  });
  final Widget leading;
  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    // Owner 2026-12-02: very light grey cards, no shadow.
    color: RiderLook.card,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 12, 16),
        child: Row(
          children: [
            SizedBox(width: 36, child: Center(child: leading)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _choiceFont(16, FontWeight.w600, _riderInk),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: _choiceFont(
                      14,
                      FontWeight.w400,
                      _riderGrey,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: RiderLook.ink),
          ],
        ),
      ),
    ),
  );
}

/// Corner brackets crossed by one line: "Använd inte Face ID".
class _CrossedGlyph extends StatelessWidget {
  const _CrossedGlyph({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CrossedPainter());
}

class _CrossedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _riderGrey
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width / 18
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final c = w * 0.28;
    final r = w * 0.12;
    for (final corner in [
      Offset.zero,
      Offset(w, 0),
      Offset(0, w),
      Offset(w, w),
    ]) {
      final dx = corner.dx == 0 ? 1.0 : -1.0;
      final dy = corner.dy == 0 ? 1.0 : -1.0;
      final path = Path()
        ..moveTo(corner.dx, corner.dy + dy * c)
        ..lineTo(corner.dx, corner.dy + dy * r)
        ..quadraticBezierTo(corner.dx, corner.dy, corner.dx + dx * r, corner.dy)
        ..lineTo(corner.dx + dx * c, corner.dy);
      canvas.drawPath(path, paint);
    }
    canvas.drawLine(Offset(w * 0.2, w * 0.2), Offset(w * 0.8, w * 0.8), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

enum _Phase { quick, changed, refused, sms }

/// v0.18.195 (owner 2026-12-02 "Yes, build", mockup
/// plan/screens-2026-12-02/face-id/mockup-faceid-v3.png; `contract.json#
/// biometricSignIn.apps.quickSignIn`): what today's sign-in screen gets when
/// this phone keeps a Face ID token. [block] replaces its bottom block;
/// [back] is the small "Logga in med Face ID" tap at the very bottom of
/// today's block after "Annan metod".
class BiometricQuick {
  const BiometricQuick({required this.block, required this.back});
  final Widget Function(VoidCallback onOtherMethod) block;
  final Widget Function(VoidCallback onBack) back;
}

/// With a kept biometric token, today's sign-in screen stays as it is (top
/// art, logo, language, steps) and only its bottom block changes:
/// "Välkommen tillbaka" + the masked number, a black "Logga in med Face ID"
/// button (the system's own scan) and a white "Annan metod" button (today's
/// block, with a small way back). A cancel or a failed scan stays here.
///
/// Owner 2026-12-02: "Yes, automatic" (`apps.autoScan`, admin setting): the
/// scan starts by itself once this screen is fully shown in the foreground,
/// once per showing (no loop). "Blur it" (`apps.scanBlur`): a white frosted
/// blur while the system scan checks. "Yes, build this" (`apps.signingIn`):
/// after the scan, a blue spinner, "Loggar in…" and Avbryt while the server
/// signs in; Avbryt or a server error goes back here (an error with a line).
class BiometricUnlockGate extends StatefulWidget {
  const BiometricUnlockGate({
    super.key,
    required this.auth,
    required this.signIn,
    this.service,
    this.onSignedIn,
  });

  final AuthController auth;

  /// Today's sign-in screen; a non-null [BiometricQuick] adds the Face ID block.
  final Widget Function(BiometricQuick? quick) signIn;
  final BiometricSignIn? service;

  /// After the unlock; default `_riderEnter`.
  final Future<void> Function(BuildContext context)? onSignedIn;

  @override
  State<BiometricUnlockGate> createState() => _BiometricUnlockGateState();
}

class _BiometricUnlockGateState extends State<BiometricUnlockGate> {
  BiometricSignIn? get _bio => widget.service ?? BiometricSignIn.instance;
  _Phase? _phase;
  BiometricMethod? _method;
  String? _phone;
  bool _busy = false;

  /// The system scan checks: the screen is blurred.
  bool _scanning = false;

  /// The scan worked and the server signs in: "Loggar in…" + Avbryt.
  bool _signingIn = false;

  /// Fable round 2 (B3): each run has a number; Avbryt or a newer run makes
  /// the older one stale (its answer only keeps the next token).
  int _runId = 0;

  /// The line under the block: no answer or a server error, a lockout,
  /// broken hardware (Fable round 3 item 24); null: none.
  String? _errorText;

  /// The automatic scan ran (or is waiting) for this showing.
  bool _autoTried = false;
  Future<void>? _inFlight;
  AppLifecycleListener? _lifecycle;

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (_bio != null) unawaited(_start());
  }

  Future<void> _start() async {
    final bio = _bio!;
    // v0.18.195 revoke fix 2 (`apps.endedByMovera`): a session the server
    // ended (not by its own expiry) never offers Face ID; the token goes.
    final refused = SignedOutNotice.refused;
    final reason = SignedOutNotice.refusedReason;
    SignedOutNotice.refused = false;
    SignedOutNotice.refusedReason = null;
    if (!BiometricSignIn.scanAllowedAfter(refused: refused, reason: reason)) {
      await bio.forget();
    }
    if (!await bio.isOn()) {
      if (mounted) setState(() => _phase = _Phase.sms);
      return;
    }
    if (_phoneApp) await _startQuick(bio);
  }

  Future<void> _startQuick(BiometricSignIn bio) async {
    _method = await bio.method();
    _phone = await bio.maskedPhone();
    final auto = await bio.autoScan();
    if (!mounted) return;
    setState(() => _phase = _Phase.quick);
    // Owner 2026-12-03 "Wait for a tap" (`apps.signedOut`): right after the
    // person's own Logga ut the scan waits for a tap; a cold start scans.
    if (auto && !SignedOutNotice.ownSignOut) _autoStartWhenShown();
  }

  /// Owner 2026-12-02 "Yes, automatic": once the route is fully shown and the
  /// app is in the foreground (iOS shows Face ID only then), once.
  void _autoStartWhenShown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoTried || _phase != _Phase.quick) return;
      final animation = ModalRoute.of(context)?.animation;
      if (animation != null && animation.status != AnimationStatus.completed) {
        void shown(AnimationStatus status) {
          if (status != AnimationStatus.completed) return;
          animation.removeStatusListener(shown);
          _autoStartWhenShown();
        }

        animation.addStatusListener(shown);
        return;
      }
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) {
        _lifecycle ??= AppLifecycleListener(
          onResume: () {
            _lifecycle?.dispose();
            _lifecycle = null;
            _autoStartWhenShown();
          },
        );
        return;
      }
      _autoTried = true;
      unawaited(_unlock());
    });
  }

  Future<void> _unlock() async {
    if (_busy) return;
    // Fable round 2 (B3): claimed before any await, so a second tap returns
    // here and the same token is never sent twice.
    _busy = true;
    final myRun = ++_runId;
    // A cancelled run still finishing keeps the next token first (S2).
    final previous = _inFlight;
    if (previous != null) {
      // Fable round 4: a spinner while the cancelled one finishes.
      setState(() => _signingIn = true);
      await previous;
    }
    if (!mounted || myRun != _runId) return;
    final run = Completer<void>();
    _inFlight = run.future;
    setState(() {
      _busy = true;
      _scanning = true;
      _signingIn = false;
      _errorText = null;
    });
    final BiometricUnlock result;
    try {
      result = await widget.auth.unlockWithBiometrics(
        _bio!,
        reason: L10n.current.bioSystemReason,
        onScanned: () {
          if (mounted && myRun == _runId) {
            setState(() {
              _scanning = false;
              _signingIn = true;
            });
          }
        },
        // Fable round 5: the screen gone (or Avbryt / a newer run): the
        // answer only keeps the next token, no session opens.
        cancelled: () => !mounted || myRun != _runId,
      );
    } finally {
      run.complete();
      if (identical(_inFlight, run.future)) _inFlight = null;
    }
    // Avbryt or a newer run: this answer only kept the next token.
    if (!mounted || myRun != _runId) return;
    setState(() {
      _busy = false;
      _scanning = false;
      _signingIn = false;
    });
    switch (result.state) {
      case BiometricUnlockState.ok:
        await (widget.onSignedIn ?? _riderEnter)(context);
      case BiometricUnlockState.off:
        setState(() => _phase = _Phase.sms);
      // A cancel or a failed scan: stay on this screen; a lockout or broken
      // hardware stays too, with a line (Fable round 3 item 24).
      case BiometricUnlockState.cancelled:
        final name = biometricMethodName(_method);
        final line = switch (result.reason) {
          'lockout' => L10n.current.bioScanLocked(name),
          'unavailable' => L10n.current.bioScanUnavailable(name),
          'failed' => L10n.current.bioScanFailed(name),
          _ => null,
        };
        if (line != null && mounted) setState(() => _errorText = line);
      // No answer or a server error: stay, with a short line.
      case BiometricUnlockState.offline:
        setState(() => _errorText = L10n.current.bioSignInError);
      case BiometricUnlockState.changed:
        setState(() => _phase = _Phase.changed);
      case BiometricUnlockState.refused:
        setState(() => _phase = _Phase.refused);
    }
  }

  void _sms() => setState(() => _phase = _Phase.sms);

  /// Avbryt under "Loggar in…": back to the clear screen at once; the answer
  /// still in flight only keeps the next token.
  void _cancelSigningIn() => setState(() {
    _runId++;
    _signingIn = false;
    _scanning = false;
    _busy = false;
  });

  Widget _blurred(Widget screen) => Stack(
    children: [
      screen,
      if (_scanning)
        Positioned.fill(
          child: ClipRect(
            key: const ValueKey('bio-scan-blur'),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.45)),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) =>
      _phoneApp ? _onPhone(context) : widget.signIn(null);

  Widget _onPhone(BuildContext context) {
    if (_bio == null || _phase == _Phase.sms) return widget.signIn(null);
    final name = biometricMethodName(_method);
    return switch (_phase) {
      // Reading the phone's store (a frame or two): the block's room only.
      null => widget.signIn(
        BiometricQuick(
          // Fable round 3 (item 27): a spinner while the store is read.
          block: (_) => const SizedBox(
            key: ValueKey('bio-quick-loading'),
            height: 220,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
          ),
          back: (_) => const SizedBox.shrink(),
        ),
      ),
      _Phase.quick => _blurred(
        widget.signIn(
          BiometricQuick(
            block: (onOtherMethod) => _signingIn
                ? BiometricSigningInBlock(onCancel: _cancelSigningIn)
                : BiometricQuickBlock(
                    method: _method,
                    maskedPhone: _phone,
                    busy: _busy,
                    error: _errorText,
                    onUnlock: () => unawaited(_unlock()),
                    onOtherMethod: onOtherMethod,
                  ),
            back: (onBack) => BiometricBackLink(method: _method, onTap: onBack),
          ),
        ),
      ),
      _ => KeyedSubtree(
        key: ValueKey(_phase == _Phase.changed ? 'bio-changed' : 'bio-refused'),
        child: _BiometricPage(
          method: _method,
          title: L10n.current.bioUnlockTitle,
          body: _phase == _Phase.changed
              ? L10n.current.bioChangedBody(name)
              : L10n.current.bioRevokedBody(name),
          button: _BlackButton(
            key: const ValueKey('bio-use-sms'),
            label: L10n.current.bioUseSms,
            onPressed: _sms,
          ),
        ),
      ),
    };
  }
}

TextStyle _font(double size, FontWeight weight, Color color) =>
    moveraFont(fontSize: size, fontWeight: weight, color: color);

/// The bottom block (mockup v3 left): Movera's fonts, button radius and colours.
class BiometricQuickBlock extends StatelessWidget {
  const BiometricQuickBlock({
    super.key,
    required this.method,
    required this.maskedPhone,
    required this.busy,
    required this.onUnlock,
    required this.onOtherMethod,
    this.error,
  });

  final BiometricMethod? method;
  final String? maskedPhone;
  final bool busy;

  /// A short line when the last Face ID sign-in failed on the server side.
  final String? error;
  final VoidCallback onUnlock;
  final VoidCallback onOtherMethod;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('bio-quick'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        L10n.current.bioWelcomeBack,
        style: _font(22, FontWeight.w600, _riderInk),
      ),
      if (maskedPhone != null) ...[
        const SizedBox(height: 2),
        Text(
          maskedPhone!,
          key: const ValueKey('bio-quick-phone'),
          style: _font(15, FontWeight.w400, _riderGrey),
        ),
      ],
      const SizedBox(height: 22),
      if (error != null) ...[
        Text(
          error!,
          key: const ValueKey('bio-quick-error'),
          style: _font(14, FontWeight.w500, const Color(0xFFB3261E)),
        ),
        const SizedBox(height: 10),
      ],
      Semantics(
        button: true,
        label: L10n.current.bioQuickButton(biometricMethodName(method)),
        excludeSemantics: true,
        onTap: busy ? null : onUnlock,
        child: SizedBox(
          height: 56,
          child: Material(
            color: RiderLook.ink,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              key: const ValueKey('bio-quick-unlock'),
              borderRadius: BorderRadius.circular(28),
              onTap: busy ? null : onUnlock,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BiometricGlyph(method: method, color: Colors.white, size: 24),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      L10n.current.bioQuickButton(biometricMethodName(method)),
                      overflow: TextOverflow.ellipsis,
                      style: _font(16, FontWeight.w600, Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      ButtonMinHeight(
        height: 52,
        child: OutlinedButton(
          key: const ValueKey('bio-quick-other'),
          onPressed: onOtherMethod,
          style: authGreyButtonStyle(),
          child: Text(
            L10n.current.bioOtherMethod,
            style: _font(16, FontWeight.w600, _riderInk),
          ),
        ),
      ),
    ],
  );
}

/// Owner 2026-12-02 (mockup-faceid-login-flow-wait.png, `apps.signingIn`):
/// the bottom block while the server signs in after the scan: a blue
/// spinner, "Loggar in…" and a white Avbryt button.
class BiometricSigningInBlock extends StatelessWidget {
  const BiometricSigningInBlock({super.key, required this.onCancel});
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('bio-signing-in'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      const Center(
        child: SizedBox(
          width: 34,
          height: 34,
          child: CircularProgressIndicator(strokeWidth: 3, color: _riderBlue),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        L10n.current.bioSigningIn,
        textAlign: TextAlign.center,
        style: _font(17, FontWeight.w600, _riderInk),
      ),
      const SizedBox(height: 22),
      ButtonMinHeight(
        height: 52,
        child: OutlinedButton(
          key: const ValueKey('bio-signing-in-cancel'),
          onPressed: onCancel,
          style: authGreyButtonStyle(),
          child: Text(
            L10n.current.bioSigningInCancel,
            style: _font(16, FontWeight.w600, _riderInk),
          ),
        ),
      ),
    ],
  );
}

/// The small "Logga in med Face ID" tap at the very bottom of today's block.
class BiometricBackLink extends StatelessWidget {
  const BiometricBackLink({
    super.key,
    required this.method,
    required this.onTap,
  });
  final BiometricMethod? method;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      key: const ValueKey('bio-back-to-quick'),
      onPressed: onTap,
      style: TextButton.styleFrom(foregroundColor: _riderInk),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BiometricGlyph(method: method, size: 18),
          const SizedBox(width: 8),
          Text(
            L10n.current.bioQuickButton(biometricMethodName(method)),
            style: _font(14, FontWeight.w600, _riderInk),
          ),
        ],
      ),
    ),
  );
}

/// v0.18.195 (owner 2026-12-02 "Yes, build this", `apps.askSignedIn`): a
/// person already signed in who was never asked gets the Face ID choice
/// screen ONCE on the next app open; after it only askAgain (once more after
/// askAgainDays) applies; never over another screen.
Future<void> askBiometricOnOpen(
  BuildContext context, {
  BiometricSignIn? service,
}) async {
  final bio = service ?? BiometricSignIn.instance;
  if (bio == null) return;
  // v0.18.195 (`status`): every open with a session tells the server what
  // this phone can do; the answer says whether the screen may be shown.
  final askScreen = await bio.reportStatus();
  if (!askScreen || !await bio.shouldAskOnOpen()) return;
  if (!context.mounted) return;
  // Fable round 3 (item 29): never over another screen (an active trip);
  // not used up, so it comes on a later open on Home.
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
  await bio.askedOnOpen();
  if (!context.mounted) return;
  await showBiometricChoice(context, bio);
}

/// v0.18.195 (owner 2026-12-02, `contract.json#biometricSignIn.invitePush`):
/// a tap on the one-time "Logga in med Face ID" push opens the choice screen
/// (nothing when Face ID is already on). False when nothing could open.
Future<bool> openBiometricChoiceFromPush(
  BuildContext? context, {
  BiometricSignIn? service,
}) async {
  final bio = service ?? BiometricSignIn.instance;
  if (!_phoneApp) return false;
  if (bio == null || context == null || !context.mounted) return false;
  if (await bio.isOn()) return true;
  if (!context.mounted) return false;
  await showBiometricChoice(context, bio);
  return true;
}

/// Home when the app opened with a kept session: [askBiometricOnOpen] once,
/// after the first frame.
class BiometricAskOnOpen extends StatefulWidget {
  const BiometricAskOnOpen({super.key, required this.child, this.service});
  final Widget child;
  final BiometricSignIn? service;

  @override
  State<BiometricAskOnOpen> createState() => _BiometricAskOnOpenState();
}

class _BiometricAskOnOpenState extends State<BiometricAskOnOpen> {
  @override
  void initState() {
    super.initState();
    if ((widget.service ?? BiometricSignIn.instance) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(askBiometricOnOpen(context, service: widget.service));
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Settings: "Logga in med Face ID". On: the scan, then the token is kept.
/// Off: the server forgets this phone and the token goes. Hidden on the web,
/// in the demo and on a phone with no biometrics.
class BiometricSettingRow extends StatefulWidget {
  const BiometricSettingRow({
    super.key,
    this.service,
    this.line,
    this.offTrack,
  });
  final BiometricSignIn? service;

  /// The switch's ground while it is off; null: the phone's own.
  final Color? offTrack;

  /// The row as a line of a list page: its drawing, words and switch. Null:
  /// a grey card of its own (Security).
  final Widget Function(Widget drawing, String title, Widget toggle)? line;

  @override
  State<BiometricSettingRow> createState() => _BiometricSettingRowState();
}

class _BiometricSettingRowState extends State<BiometricSettingRow> {
  BiometricSignIn? get _bio => widget.service ?? BiometricSignIn.instance;
  BiometricMethod? _method;
  bool _on = false;
  bool _ready = false;

  /// Fable round 3 (item 28): hidden when the country has Face ID off.
  bool _countryOn = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final bio = _bio;
    if (bio == null) return;
    final method = await bio.method();
    final on = await bio.isOn();
    final countryOn = await bio.countryOn();
    if (!mounted) return;
    setState(() {
      _countryOn = countryOn;
      _method = method;
      _on = on;
      _ready = true;
    });
  }

  Future<void> _set(bool value) async {
    final bio = _bio;
    if (bio == null || _busy) return;
    setState(() => _busy = true);
    if (value) {
      final ok = await bio.enable(reason: L10n.current.bioEnableReason);
      // Fable round 3 (item 28): a failed turn-on says so.
      if (!ok && mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              L10n.current.bioSwitchFailed(biometricMethodName(_method)),
            ),
          ),
        );
      }
    } else {
      await bio.disable();
    }
    final on = await bio.isOn();
    if (!mounted) return;
    setState(() {
      _on = on;
      _busy = false;
    });
  }

  static const _spinner = Padding(
    padding: EdgeInsets.only(right: 6),
    child: SizedBox(
      key: ValueKey('settings-biometric-busy'),
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      _phoneApp ? _onPhone(context) : const SizedBox.shrink();

  Widget _onPhone(BuildContext context) {
    if (_bio == null || !_ready || _method == null || !_countryOn) {
      return const SizedBox.shrink();
    }
    if (widget.line case final line?) {
      return MergeSemantics(
        key: const ValueKey('settings-biometric'),
        child: line(
          Center(
            child: BiometricGlyph(
              method: _method,
              size: 23,
              color: const Color(0xFF35383F),
              stroke: 6,
            ),
          ),
          L10n.current.bioSettingRow(biometricMethodName(_method)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy) _spinner,
              Switch.adaptive(
                key: const ValueKey('settings-biometric-switch'),
                value: _on,
                activeThumbColor: Colors.white,
                activeTrackColor: RiderLook.blue,
                inactiveTrackColor: widget.offTrack,
                onChanged: _busy ? null : _set,
              ),
            ],
          ),
        ),
      );
    }
    // A card of its own (Account › Security), with the space under it.
    return Container(
      key: const ValueKey('settings-biometric'),
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2F7),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: Center(child: BiometricGlyph(method: _method, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              L10n.current.bioSettingRow(biometricMethodName(_method)),
              style: const TextStyle(
                color: _ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // Fable round 3 (item 27): a spinner while it turns on or off.
          if (_busy) _spinner,
          Switch(
            key: const ValueKey('settings-biometric-switch'),
            value: _on,
            activeTrackColor: _ink,
            onChanged: _busy ? null : _set,
          ),
        ],
      ),
    );
  }
}

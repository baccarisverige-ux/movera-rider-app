import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/features/auth/presentation/auth_navigation.dart';

/// Contract v0.18.189 (`contract.json#biometricSignIn.apps`; owner
/// 2026-11-29 "Build now", mockups v5 + flow video "Yes, build"): the opt-in
/// sheet after an SMS sign-in, the unlock screen behind the phone's own scan,
/// the fallback, and the settings switch. Black and white, Apple-simple:
/// a thin Face ID glyph, a title, one short line, one black button, a link.

const _ink = Color(0xFF000000);
const _grey = Color(0xFF8E8E93);
const _red = Color(0xFFD70015);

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
  color: _grey,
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
  });

  final BiometricMethod? method;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (method == BiometricMethod.touchId ||
        method == BiometricMethod.fingerprint) {
      return Icon(Icons.fingerprint, size: size, color: color, weight: 200);
    }
    return CustomPaint(size: Size.square(size), painter: _FaceIdPainter(color));
  }
}

class _FaceIdPainter extends CustomPainter {
  _FaceIdPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 96;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s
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
  bool shouldRepaint(_FaceIdPainter old) => old.color != color;
}

class _BlackButton extends StatelessWidget {
  const _BlackButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 48,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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

class _Link extends StatelessWidget {
  const _Link({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: _grey,
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
    ),
    child: Text(label),
  );
}

/// The one layout of every screen here: glyph, title, line; button, link.
class _BiometricPage extends StatelessWidget {
  const _BiometricPage({
    required this.method,
    required this.title,
    required this.body,
    this.glyphColor = _ink,
    this.button,
    this.link,
  });

  final BiometricMethod? method;
  final String title;
  final String body;
  final Color glyphColor;
  final Widget? button;
  final Widget? link;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          children: [
            const Spacer(flex: 3),
            BiometricGlyph(method: method, color: glyphColor),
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
                children: [
                  ?button,
                  if (link != null) ...[const SizedBox(height: 8), link!],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The opt-in sheet, right after an SMS sign-in (at most 2 times per phone).
/// Ja: the phone's scan once, then the token is kept. Never on app start.
Future<void> offerBiometricSignIn(
  BuildContext context, {
  BiometricSignIn? service,
}) async {
  final bio = service ?? BiometricSignIn.instance;
  if (bio == null) return;
  // A shared phone: another account's Face ID never stays after this sign-in.
  await bio.afterSmsSignIn();
  if (!await bio.shouldOffer()) return;
  final method = await bio.method();
  if (!context.mounted) return;
  await bio.offered();
  if (!context.mounted) return;
  // The app's own sheet (MoveraSheet, architecture guard).
  final yes = await MoveraSheet.show<bool>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        key: const ValueKey('bio-opt-in'),
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BiometricGlyph(method: method),
            const SizedBox(height: 36),
            Text(
              L10n.current.bioOptInTitle(biometricMethodName(method)),
              textAlign: TextAlign.center,
              style: _title(),
            ),
            const SizedBox(height: 8),
            Text(
              L10n.current.bioOptInBody,
              textAlign: TextAlign.center,
              style: _body(),
            ),
            const SizedBox(height: 40),
            _BlackButton(
              key: const ValueKey('bio-opt-in-yes'),
              label: L10n.current.bioYes,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            _Link(
              key: const ValueKey('bio-opt-in-not-now'),
              label: L10n.current.bioNotNow,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    ),
  );
  if (yes == true) await bio.enable(reason: L10n.current.bioSystemReason);
}

enum _Phase { scanning, failed, changed, refused, sms }

/// The app's Sign in when the phone keeps a biometric token: the phone's
/// scan starts at once, with no tap; the unlock screen is only behind the
/// system prompt. Success: straight in. Failure or cancel: Försök igen /
/// Logga in med SMS. No token (or the demo): the SMS sign-in at once.
class BiometricUnlockGate extends StatefulWidget {
  const BiometricUnlockGate({
    super.key,
    required this.auth,
    required this.signIn,
    this.service,
    this.onSignedIn,
  });

  final AuthController auth;
  final Widget Function() signIn;
  final BiometricSignIn? service;

  /// After the unlock; default `enterMoveraApp`.
  final Future<void> Function(BuildContext context)? onSignedIn;

  @override
  State<BiometricUnlockGate> createState() => _BiometricUnlockGateState();
}

class _BiometricUnlockGateState extends State<BiometricUnlockGate> {
  static Future<void> _enter(BuildContext context) async =>
      enterMoveraApp(context);

  BiometricSignIn? get _bio => widget.service ?? BiometricSignIn.instance;
  _Phase? _phase;
  BiometricMethod? _method;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_bio != null) unawaited(_start());
  }

  Future<void> _start() async {
    final bio = _bio!;
    if (!await bio.isOn()) {
      if (mounted) setState(() => _phase = _Phase.sms);
      return;
    }
    _method = await bio.method();
    if (!mounted) return;
    setState(() => _phase = _Phase.scanning);
    await _unlock();
  }

  Future<void> _unlock() async {
    if (_busy) return;
    _busy = true;
    if (mounted) setState(() => _phase = _Phase.scanning);
    final result = await widget.auth.unlockWithBiometrics(
      _bio!,
      reason: L10n.current.bioSystemReason,
    );
    _busy = false;
    if (!mounted) return;
    switch (result.state) {
      case BiometricUnlockState.ok:
        await (widget.onSignedIn ?? _enter)(context);
      case BiometricUnlockState.off:
        setState(() => _phase = _Phase.sms);
      case BiometricUnlockState.cancelled || BiometricUnlockState.offline:
        setState(() => _phase = _Phase.failed);
      case BiometricUnlockState.changed:
        setState(() => _phase = _Phase.changed);
      case BiometricUnlockState.refused:
        setState(() => _phase = _Phase.refused);
    }
  }

  void _sms() => setState(() => _phase = _Phase.sms);

  @override
  Widget build(BuildContext context) {
    if (_bio == null || _phase == _Phase.sms) return widget.signIn();
    final name = biometricMethodName(_method);
    return switch (_phase) {
      // Behind the system prompt: no button (the scan already runs).
      null || _Phase.scanning => KeyedSubtree(
        key: const ValueKey('bio-unlock'),
        child: _BiometricPage(
          method: _method,
          title: L10n.current.bioUnlockTitle,
          body: L10n.current.bioUnlockBody(name),
        ),
      ),
      _Phase.failed => KeyedSubtree(
        key: const ValueKey('bio-failed'),
        child: _BiometricPage(
          method: _method,
          glyphColor: _red,
          title: L10n.current.bioFailTitle(name),
          body: L10n.current.bioFailBody,
          button: _BlackButton(
            key: const ValueKey('bio-retry'),
            label: L10n.current.bioRetry,
            onPressed: _unlock,
          ),
          link: _Link(
            key: const ValueKey('bio-use-sms'),
            label: L10n.current.bioUseSms,
            onPressed: _sms,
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

/// Settings: "Logga in med Face ID". On: the scan, then the token is kept.
/// Off: the server forgets this phone and the token goes. Hidden on the web,
/// in the demo and on a phone with no biometrics.
class BiometricSettingRow extends StatefulWidget {
  const BiometricSettingRow({super.key, this.service});
  final BiometricSignIn? service;

  @override
  State<BiometricSettingRow> createState() => _BiometricSettingRowState();
}

class _BiometricSettingRowState extends State<BiometricSettingRow> {
  BiometricSignIn? get _bio => widget.service ?? BiometricSignIn.instance;
  BiometricMethod? _method;
  bool _on = false;
  bool _ready = false;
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
    if (!mounted) return;
    setState(() {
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
      await bio.enable(reason: L10n.current.bioSystemReason);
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

  @override
  Widget build(BuildContext context) {
    if (_bio == null || !_ready || _method == null) {
      return const SizedBox.shrink();
    }
    // A card of its own (Account › Security), with the space under it.
    return Container(
      key: const ValueKey('settings-biometric'),
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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

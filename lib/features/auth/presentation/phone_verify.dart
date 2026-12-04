import 'dart:async';

import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/keyboard_done_bar.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/application/auth_error_message.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/auth/domain/phone_country.dart';
import 'package:movera_rider/features/auth/presentation/auth_navigation.dart';
import 'package:movera_rider/features/auth/presentation/rider_name.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_controls.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';
import 'package:movera_rider/features/auth/presentation/widgets/slow_server_note.dart';
import 'package:pinput/pinput.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Step 2: enter the code. It has as many boxes as the server says
/// ([OtpChallenge.codeLength]: 4 for a test number's code, 6 for a code
/// sent by SMS, contract v0.18.133). Verify unlocks at the last digit;
/// resend unlocks when the server's retry window has passed.
class PhoneVerification extends StatefulWidget {
  /// Whether this build runs in a browser (tests set it).
  @visibleForTesting
  static bool? debugWeb;

  /// iPhone Safari (and Chrome on Android) open the keyboard only for a
  /// field the rider taps: a field the page focuses by itself gets no
  /// keyboard, and the first tap then lands on a field that is already
  /// focused, so nothing happens until a tap elsewhere and a second tap
  /// (owner, live test 2026-10-26). In a browser the code field waits for
  /// the tap; the installed apps open the keyboard at once.
  static bool get autofocusCode => !(debugWeb ?? kIsWeb);

  /// Owner 2026-10-29, decision 9b: in a browser EVERY tap on the code
  /// field must open the keyboard, also when the field still has focus
  /// (after a wrong code, after "Resend code", after the keyboard was
  /// closed by a swipe or a tap outside). A tap on a focused field asks
  /// for nothing new, so the browser keeps its keyboard closed; the tap
  /// therefore lets go of the focus and takes it again, inside the tap.
  static bool get refocusOnTap => debugWeb ?? kIsWeb;

  const PhoneVerification({
    super.key,
    this.challenge,
    this.phoneNumber,
    this.controller,
    this.clock,
  });

  final OtpChallenge? challenge;
  final String? phoneNumber;
  final AuthController? controller;

  /// The wall clock the resend window is measured on (tests).
  final DateTime Function()? clock;

  @override
  State<PhoneVerification> createState() => _PhoneVerificationState();
}

class _PhoneVerificationState extends State<PhoneVerification> {
  late final AuthController _auth;
  final _pin = TextEditingController();
  final _pinFocus = FocusNode();
  OtpChallenge? _challenge;
  int _secondsUntilResend = 0;
  Timer? _ticker;
  bool _submitting = false;
  bool _resending = false;
  String? _error;
  String? _info;

  /// Owner decision 3: 5 wrong codes spent the code; the resend control is
  /// highlighted until a new code is sent.
  bool _tooManyWrong = false;

  String? get _phone => _challenge?.phone ?? widget.phoneNumber;

  /// How many boxes: the challenge's code length (4 with no challenge).
  int get _codeLength =>
      _challenge?.codeLength ?? OtpChallenge.defaultCodeLength;

  bool _complete(String code) =>
      RegExp('^[0-9]{$_codeLength}\$').hasMatch(code);

  @override
  void initState() {
    super.initState();
    _auth = widget.controller ?? AppScope.instance.auth;
    _challenge = widget.challenge;
    final challenge = _challenge;
    if (challenge != null) _startResendWindow(challenge.retryAfter);
    _pin.addListener(_pinChanged);
    _pinFocus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pin.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  /// True while a wrong code is being cleared from the boxes, so the
  /// error line stays (v0.18.2 `auth.codeClearOnWrong`).
  bool _clearingWrongCode = false;

  /// The complete code the last digit already sent (v0.18.2
  /// `auth.codeAutoSubmit`): the same code is not sent by itself twice.
  String? _autoSent;

  void _pinChanged() {
    if (_clearingWrongCode) return;
    if (!_complete(_pin.text.trim())) _autoSent = null;
    setState(() {
      // v0.18.5 G1-B3: "Too many wrong tries" stays until a new code.
      if (_error != null && !_tooManyWrong) _error = null;
    });
  }

  /// v0.18.2 `auth.codeAutoSubmit` (owner 2026-10-30, "Check by itself
  /// (Recommended)"): the last digit sends the code at once, one call per
  /// complete code. Verify stays for slow connections; while a check runs
  /// it is busy, so a tap on it sends nothing more.
  void _codeCompleted(String value) {
    final code = value.trim();
    setState(() {});
    if (!_complete(code) || _submitting || _tooManyWrong || _autoSent == code) {
      return;
    }
    _autoSent = code;
    unawaited(_verify());
  }

  /// v0.18.2 `auth.codeClearOnWrong` (owner 2026-10-30, "Clear boxes
  /// (Recommended)"): a wrong code empties the boxes; the error line stays
  /// and the field keeps its focus for the next code.
  void _clearWrongCode() {
    _clearingWrongCode = true;
    try {
      _pin.clear();
    } finally {
      _clearingWrongCode = false;
    }
    _autoSent = null;
    if (!_pinFocus.hasFocus) _pinFocus.requestFocus();
  }

  /// Counts the server's retry window down once a second.
  ///
  /// rider-r4-11: a suspended app or a throttled web tab fires the timer
  /// once after a long gap, so the wait left is measured, not counted per
  /// callback: whichever of the wall clock and the timer's own tick count
  /// has seen more time pass.
  /// v0.18.14 `otp_locked_today`: no code is checked and Send code waits
  /// for the server's wait.
  void _lockedToday(Object error) {
    if (!isLockedToday(error)) return;
    setState(() => _tooManyWrong = true);
    final wait = error is ApiError ? error.retryAfter : null;
    if (wait != null) _startResendWindow(wait);
  }

  void _startResendWindow(Duration wait) {
    _ticker?.cancel();
    final seconds = wait.inSeconds + (wait.inMilliseconds % 1000 == 0 ? 0 : 1);
    _secondsUntilResend = seconds;
    if (seconds <= 0) return;
    final now = widget.clock ?? DateTime.now;
    final allowedAt = now().add(Duration(seconds: seconds));
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final byClock = allowedAt.difference(now()).inMilliseconds;
      final left = min(seconds - timer.tick, (byClock / 1000).ceil());
      setState(() => _secondsUntilResend = max(0, left));
      if (_secondsUntilResend <= 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    if (_resending) return;
    final phone = _phone?.trim();
    if (phone == null || phone.isEmpty) {
      setState(() => _error = context.l10n.reenterPhone);
      return;
    }
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    try {
      final next = await _auth.requestOtp(phone: phone, link: _challenge?.link);
      if (!mounted) return;
      _pin.clear();
      setState(() {
        _challenge = next;
        _info = context.l10n.newCodeSent;
        _tooManyWrong = false;
      });
      _startResendWindow(next.retryAfter);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(error, AuthAction.sendCode));
      _lockedToday(error);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _verify() async {
    // v0.18.5 G1-B3: the code is spent; only a new code can be checked.
    if (_submitting || _tooManyWrong) return;
    final challenge = _challenge;
    final code = _pin.text.trim();
    if (challenge == null) {
      setState(() => _error = context.l10n.requestNewCode);
      return;
    }
    // rider-u73: no device-clock expiry check; the server answers 410 for
    // an expired code and authErrorMessage says so.
    if (!_complete(code)) return;
    setState(() {
      _submitting = true;
      _error = null;
      _info = null;
    });
    try {
      final result = await _auth.verifyOtp(challenge: challenge, code: code);
      if (!mounted) return;
      _ticker?.cancel();
      // v0.18.189 / v0.18.195 (contract.json#biometricSignIn.apps.offer):
      // after an SMS sign-in, the Face ID choice screen (at most twice per
      // phone); the masked number for "Välkommen tillbaka".
      await offerBiometricSignIn(context, phone: challenge.phone);
      if (!mounted) return;
      if (result.isNewRider) {
        // Keeps the root gate mounted (see enterMoveraApp).
        showMoveraRoot(
          RiderNameScreen(initialName: challenge.link?.name),
          navigator: Navigator.of(context),
        );
      } else {
        enterMoveraApp(context);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = authErrorMessage(error, AuthAction.verifyCode);
        if (isTooManyWrongCodes(error)) _tooManyWrong = true;
      });
      _lockedToday(error);
      if (isWrongCode(error)) _clearWrongCode();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phone;
    final complete = _complete(_pin.text.trim());
    // rider-r3-10: no way back while the code is being checked. Leaving
    // here unmounted the screen that opens the app (or the new-rider name
    // step) once the verify signs the rider in, so a signed-in rider was
    // left on the Sign in form.
    // Owner 2026-12-04 (Fable): iOS number pad has no return key; a white
    // done bar sits on the keyboard, on this screen only.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final showBar =
        defaultTargetPlatform == TargetPlatform.iOS &&
        !(PhoneVerification.debugWeb ?? kIsWeb) &&
        _pinFocus.hasFocus &&
        keyboard > 0;
    return PopScope(
      canPop: !_submitting,
      child: Stack(
        children: [
          _content(context, phone, complete, barShown: showBar),
          if (showBar)
            Positioned(
              left: 0,
              right: 0,
              bottom: keyboard,
              child: KeyboardDoneBar(
                key: const ValueKey('sms-done-bar'),
                onDone: _keyboardDone,
              ),
            ),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context,
    String? phone,
    bool complete, {
    bool barShown = false,
  }) {
    return AuthScaffold(
      step: 2,
      onBack: () => Navigator.of(context).maybePop(),
      headline: context.l10n.enterYourCodeHead,
      headlineAccent: context.l10n.enterYourCodeAccent,
      lede: phone == null || phone.trim().isEmpty
          ? Text(context.l10n.codeSentToPhone)
          : Text.rich(
              TextSpan(
                text: context.l10n.sentTo,
                children: [
                  TextSpan(
                    text: displayPhoneNumber(phone.trim()),
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // G1-B6: screen readers name the code boxes.
          MergeSemantics(
            child: Semantics(
              label: context.l10n.authCodeFieldLabel,
              child: _codeBoxes(),
            ),
          ),
          if (_error != null) AuthErrorText(_error!),
          if (_info != null && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _info!,
                  textAlign: TextAlign.center,
                  style: AuthText.cardSub().copyWith(color: AuthColors.green),
                ),
              ),
            ),
          if (AppEnv.current.authPreview) ...[
            const SizedBox(height: 12),
            AuthNote(
              icon: Icons.info_outline_rounded,
              text: context.l10n.demoCode,
            ),
          ],
          SlowServerNote(busy: _submitting || _resending),
          const SizedBox(height: 16),
          Center(child: _resendRow()),
          const SizedBox(height: 16),
          AuthNote(
            icon: Icons.verified_user_outlined,
            text: context.l10n.neverAskCode,
          ),
          const SizedBox(height: 14),
          AuthPrimaryButton(
            key: const ValueKey('auth-verify'),
            label: context.l10n.verify,
            showArrow: false,
            busy: _submitting,
            // v0.18.5 G1-B3 (`auth.signInErrors.otp_too_many_attempts`):
            // after the 5th wrong code Verify is off until a new code.
            onPressed: complete && !_tooManyWrong ? _verify : null,
          ),
          // The done bar covers the 44 pt above the keyboard: the page
          // scrolls that much further, so nothing stays under it.
          if (barShown) const SizedBox(height: KeyboardDoneBar.height),
        ],
      ),
    );
  }

  /// The width of one code box. Four boxes keep their 68 (as before); six
  /// share the row, at most 68 and never under 36 each.
  static const _boxWidth = 68.0;
  static const _boxGap = 8.0;

  /// The code boxes: [_codeLength] of them, one row.
  Widget _codeBoxes() {
    final length = _codeLength;
    // The card is edge to edge with [AuthScaffold.cardSidePadding] on each
    // side, so the row is that much narrower than the screen. (No
    // LayoutBuilder: the page measures the card's height first.)
    final room =
        MediaQuery.sizeOf(context).width - 2 * AuthScaffold.cardSidePadding;
    final width = length <= OtpChallenge.defaultCodeLength
        ? _boxWidth
        : ((room - (length - 1) * _boxGap) / length)
              .clamp(36.0, _boxWidth)
              .toDouble();
    return Pinput(
      keyboardAppearance: MoveraKeyboard.appearance,
      enableSuggestions: MoveraKeyboard.enableSuggestions,
      key: const ValueKey('auth-code'),
      length: length,
      controller: _pin,
      focusNode: _pinFocus,
      autofocus: PhoneVerification.autofocusCode,
      onTap: _refocus,
      // Owner decision 7: one-time-code autofill (iOS, the web's
      // autocomplete="one-time-code", Android autofill services).
      autofillHints: const [AutofillHints.oneTimeCode],
      keyboardType: TextInputType.number,
      forceErrorState: _error != null,
      onCompleted: _codeCompleted,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      defaultPinTheme: _box(width: width),
      focusedPinTheme: _box(width: width, focused: true),
      submittedPinTheme: _box(width: width),
      errorPinTheme: _box(width: width, error: true),
    );
  }

  /// The done tick: a complete code is checked (once: not again if the last
  /// digit already sent it), otherwise the keyboard closes.
  void _keyboardDone() {
    final code = _pin.text.trim();
    if (_complete(code) &&
        !_submitting &&
        !_tooManyWrong &&
        _autoSent != code) {
      _autoSent = code;
      unawaited(_verify());
      return;
    }
    _pinFocus.unfocus();
  }

  void _refocus() {
    if (!PhoneVerification.refocusOnTap || !_pinFocus.hasFocus) return;
    // Both changes are applied at once, not in the next microtask, so the
    // browser sees its text field blurred and focused again while the tap
    // (pointerup) is still being handled; only then does it open the
    // keyboard.
    _pinFocus.unfocus();
    FocusManager.instance.applyFocusChangesIfNeeded();
    _pinFocus.requestFocus();
    FocusManager.instance.applyFocusChangesIfNeeded();
  }

  /// Owner round 3: each digit on its own underline, ink while focused.
  PinTheme _box({
    double width = _boxWidth,
    bool focused = false,
    bool error = false,
  }) {
    return PinTheme(
      width: width,
      height: 66,
      textStyle: GoogleFonts.urbanist(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: AuthColors.ink,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: authUnderlineColor(focused: focused, error: error),
            width: focused ? 2 : 1.2,
          ),
        ),
      ),
    );
  }

  Widget _resendRow() {
    final wait = _secondsUntilResend;
    final style = AuthText.cardSub();
    if (_resending) {
      return const SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: AuthColors.ink),
      );
    }
    if (wait > 0 && _tooManyWrong) {
      return DecoratedBox(
        key: const ValueKey('auth-resend-wait-highlight'),
        decoration: BoxDecoration(
          color: AuthColors.green.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: _waitRow(wait, style),
        ),
      );
    }
    if (wait > 0) return _waitRow(wait, style);
    return _resendButton();
  }

  Widget _waitRow(int wait, TextStyle style) {
    final mm = wait ~/ 60;
    final ss = (wait % 60).toString().padLeft(2, '0');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.schedule_rounded, size: 16, color: AuthColors.muted),
        const SizedBox(width: 7),
        Text.rich(
          TextSpan(
            text: context.l10n.resendCodeIn,
            children: [
              TextSpan(
                text: '$mm:$ss',
                style: const TextStyle(
                  color: AuthColors.green,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          style: style,
        ),
      ],
    );
  }

  Widget _resendButton() {
    return TextButton(
      key: ValueKey(_tooManyWrong ? 'auth-resend-highlight' : 'auth-resend'),
      onPressed: _resend,
      style: TextButton.styleFrom(
        foregroundColor: _tooManyWrong ? Colors.white : AuthColors.green,
        backgroundColor: _tooManyWrong ? AuthColors.green : null,
        shape: const StadiumBorder(),
        padding: EdgeInsets.symmetric(horizontal: _tooManyWrong ? 18 : 8),
        minimumSize: const Size(0, 36),
      ),
      child: Text(
        context.l10n.resendCode,
        style: GoogleFonts.urbanist(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

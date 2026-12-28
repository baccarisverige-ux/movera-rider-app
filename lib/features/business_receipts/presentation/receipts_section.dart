import 'dart:async';

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/auth/application/auth_error_message.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

/// Payment screens D-5 (owner pictures 9a–9g): "Receipts" with the rider's
/// Business work e-mail, at the bottom of the Payments tab and of the
/// Payment sheet (mounted there in step D-2; shown for Business only).
/// 9d add row → 9e address + Verify → 9f code + Resend + "Code sent to … ·
/// Change" → 9g envelope + address + Verified. Hidden when the server has no
/// such route. The address is never logged.
class ReceiptsSection extends StatefulWidget {
  const ReceiptsSection({super.key, required this.controller});

  final BusinessReceiptEmailController controller;

  /// The orange of "Add work e-mail to get receipts" (picture 9d).
  static const Color hint = Color(0xFFB54708);

  /// How a verified rider changes the address (9g; owner decision pending,
  /// option (a)): a tap on the verified row opens the address field under
  /// the kept verified row. The only place this behaviour is switched.
  static const bool verifiedRowOpensChange = true;

  @override
  State<ReceiptsSection> createState() => _ReceiptsSectionState();
}

const Color _ink = RiderLook.ink;
const Color _grey = RiderLook.muted;
const Color _red = Color(0xFFD92D20);

class _ReceiptsSectionState extends State<ReceiptsSection> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  Timer? _tick;

  BusinessReceiptEmailController get _c => widget.controller;

  TextStyle _t(
    double size, {
    bool strong = false,
    FontWeight? weight,
    Color color = _ink,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight ?? (strong ? FontWeight.w600 : FontWeight.w400),
    color: color,
    height: 1.25,
  );

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _changed();
  }

  @override
  void didUpdateWidget(ReceiptsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _tick?.cancel();
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Keeps the Resend countdown moving while it runs (from the server's
  /// resendAt); stops when Resend works.
  void _changed() {
    if (_c.phase == WorkEmailPhase.editing && _address.text != _c.draftEmail) {
      _address.text = _c.draftEmail;
    }
    if (_c.phase != WorkEmailPhase.code) _code.clear();
    final ticking = _c.phase == WorkEmailPhase.code && !_c.canResend;
    if (ticking && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (_c.canResend || _c.phase != WorkEmailPhase.code) {
          _tick?.cancel();
          _tick = null;
        }
      });
    }
    if (mounted) setState(() {});
  }

  String _clock(Duration d) {
    final s = d.inSeconds + (d.inMilliseconds % 1000 == 0 ? 0 : 1);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  String? _errorText(AppLocalizations l10n) {
    final e = _c.error;
    if (e == null) return null;
    return switch (e.kind) {
      WorkEmailErrorKind.invalidEmail => l10n.workEmailInvalid,
      WorkEmailErrorKind.wrongCode => l10n.workEmailWrongCode,
      WorkEmailErrorKind.expired => l10n.workEmailExpired,
      WorkEmailErrorKind.tooManyWrong => l10n.workEmailTooManyWrong,
      WorkEmailErrorKind.tooManyCodes => l10n.workEmailTooManyCodes,
      WorkEmailErrorKind.resendTooSoon =>
        e.wait == null || e.wait! <= Duration.zero
            ? l10n.errTooManyWait
            : l10n.workEmailWaitIn(authWaitText(e.wait!)),
      WorkEmailErrorKind.notSent => l10n.workEmailNotSent,
      WorkEmailErrorKind.offline => l10n.errOffline,
      WorkEmailErrorKind.failed => l10n.workEmailFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final phase = _c.phase;
    if (phase == WorkEmailPhase.loading || phase == WorkEmailPhase.hidden) {
      return const SizedBox.shrink(key: ValueKey('receipts-hidden'));
    }
    final l10n = context.l10n;
    final error = _errorText(l10n);
    final verified = _c.verified;
    return Padding(
      key: const ValueKey('receipts-section'),
      padding: const EdgeInsets.symmetric(horizontal: RiderLook.side),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              header: true,
              child: Text(l10n.receiptsTitle, style: RiderGroupHeading.style),
            ),
          ),
          const SizedBox(height: 8),
          // Change keeps the verified address shown until the new one is.
          if (verified != null && phase != WorkEmailPhase.verified)
            _verifiedRow(l10n, verified.email, tappable: false),
          switch (phase) {
            WorkEmailPhase.add => _addRow(l10n),
            WorkEmailPhase.editing => _addressBox(l10n),
            WorkEmailPhase.code => _codeBox(l10n),
            WorkEmailPhase.verified => _verifiedRow(
              l10n,
              verified!.email,
              tappable: true,
            ),
            _ => const SizedBox.shrink(),
          },
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                key: const ValueKey('receipts-error'),
                style: _t(13.5, color: _red),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rowShell({
    required Widget leading,
    required Widget title,
    Widget? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    required Key key,
  }) {
    final row = RiderFreeRow(
      leading: leading,
      trailing: trailing,
      children: [title, ?subtitle],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RiderGreyCard(
        key: onTap == null ? key : null,
        margin: EdgeInsets.zero,
        child: onTap == null
            ? row
            : InkWell(key: key, onTap: onTap, child: row),
      ),
    );
  }

  /// 9d.
  Widget _addRow(AppLocalizations l10n) => _rowShell(
    key: const ValueKey('receipts-add'),
    onTap: _c.beginAdd,
    leading: const RiderStickerIcon(RiderSticker.plusWhite, size: 30),
    title: Text(l10n.workEmailTitle, style: RiderRow.titleStyle),
    subtitle: Text(
      l10n.workEmailAddHint,
      // On the light page as the other small lines (owner 2026-12-27).
      style: RiderCardGround.maybeOf(context) == null
          ? RiderRow.subtitleStyle.copyWith(color: ReceiptsSection.hint)
          : RiderRow.subtitleStyle,
    ),
    trailing: const RiderChevron(),
  );

  /// 9g (and above the field while a new address is checked). Owner
  /// 2026-12-16, option (a): a tap on the verified row opens the field for
  /// a new address; screen readers hear one button
  /// "Work e-mail, Verified, <address>, Change".
  Widget _verifiedRow(
    AppLocalizations l10n,
    String email, {
    required bool tappable,
  }) {
    final opensChange = tappable && ReceiptsSection.verifiedRowOpensChange;
    final row = _verifiedRowBody(l10n, email, tappable, opensChange);
    if (!opensChange) return row;
    return Semantics(
      container: true,
      button: true,
      label: [
        l10n.workEmailTitle,
        l10n.workEmailVerified,
        email,
        l10n.workEmailChange,
      ].join(', '),
      onTap: _c.beginChange,
      excludeSemantics: true,
      child: row,
    );
  }

  Widget _verifiedRowBody(
    AppLocalizations l10n,
    String email,
    bool tappable,
    bool opensChange,
  ) => _rowShell(
    key: ValueKey(tappable ? 'receipts-verified' : 'receipts-verified-kept'),
    onTap: opensChange ? _c.beginChange : null,
    leading: const RiderStickerIcon(RiderSticker.mail, size: 30),
    title: Text(
      email,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: RiderRow.titleStyle,
    ),
    subtitle: Text(l10n.workEmailVerified, style: RiderRow.subtitleStyle),
    trailing: const RiderBlueCheck(),
  );

  BoxDecoration get _box => BoxDecoration(
    borderRadius: BorderRadius.circular(13),
    border: Border.all(color: RiderLook.blue, width: 5 / 3),
  );

  /// 9e.
  Widget _addressBox(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        key: const ValueKey('receipts-address-box'),
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.only(left: 16, right: 4),
        decoration: _box,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('receipts-address'),
                controller: _address,
                keyboardAppearance: MoveraKeyboard.appearance,
                autocorrect: MoveraKeyboard.autocorrect,
                enableSuggestions: MoveraKeyboard.enableSuggestions,
                textInputAction: MoveraKeyboard.action,
                keyboardType: TextInputType.emailAddress,
                textCapitalization: TextCapitalization.none,
                enabled: !_c.busy,
                style: _t(16.5),
                onChanged: _c.setDraft,
                onSubmitted: (value) => unawaited(_c.submitEmail(value)),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: l10n.workEmailFieldLabel,
                  semanticCounterText: '',
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('receipts-verify'),
              onPressed: _c.busy
                  ? null
                  : () => unawaited(_c.submitEmail(_address.text)),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: _ink,
              ),
              child: Text(l10n.workEmailVerify, style: _t(16.5, strong: true)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(l10n.workEmailWeSend, style: _t(13.5, color: _grey)),
    ],
  );

  /// 9f.
  Widget _codeBox(AppLocalizations l10n) {
    final typed = _code.text;
    final shown = List.generate(
      BusinessReceiptEmailController.codeLength,
      (i) => i < typed.length ? typed[i] : '_',
    ).join(' ');
    final left = _c.resendIn;
    final email = _c.codeEmail ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const ValueKey('receipts-code-box'),
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.only(left: 16, right: 4),
          decoration: _box,
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ExcludeSemantics(
                      child: Text(
                        shown,
                        key: const ValueKey('receipts-code-shown'),
                        style: _t(18, strong: true).copyWith(letterSpacing: 1),
                      ),
                    ),
                    // The real field: invisible text over the digits shown.
                    Opacity(
                      opacity: 0.02,
                      child: TextField(
                        key: const ValueKey('receipts-code'),
                        controller: _code,
                        keyboardAppearance: MoveraKeyboard.appearance,
                        autocorrect: MoveraKeyboard.autocorrect,
                        enableSuggestions: MoveraKeyboard.enableSuggestions,
                        textInputAction: MoveraKeyboard.action,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(
                            BusinessReceiptEmailController.codeLength,
                          ),
                        ],
                        enabled: !_c.busy,
                        showCursor: false,
                        style: _t(18),
                        onChanged: (value) {
                          setState(() {});
                          if (value.length ==
                              BusinessReceiptEmailController.codeLength) {
                            unawaited(_c.submitCode(value));
                          }
                        },
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          labelText: l10n.workEmailCodeLabel,
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          labelStyle: const TextStyle(
                            color: Colors.transparent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const ValueKey('receipts-resend'),
                onPressed: _c.canResend ? () => unawaited(_c.resend()) : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  foregroundColor: _ink,
                  disabledForegroundColor: _grey,
                ),
                child: Text(
                  left == Duration.zero
                      ? l10n.workEmailResend
                      : l10n.workEmailResendIn(_clock(left)),
                  style: _t(
                    15,
                    strong: left == Duration.zero,
                    color: left == Duration.zero ? _ink : _grey,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${l10n.workEmailCodeSentTo(email)} · ',
              style: _t(13.5, color: _grey),
            ),
            Semantics(
              button: true,
              child: GestureDetector(
                key: const ValueKey('receipts-change'),
                behavior: HitTestBehavior.opaque,
                onTap: _c.changeAddress,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.workEmailChange,
                    style: _t(13.5, color: _ink).copyWith(
                      decoration: TextDecoration.underline,
                      decorationColor: _ink,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

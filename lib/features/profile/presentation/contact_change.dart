import 'dart:async';

import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/features/auth/application/auth_error_message.dart';
import 'package:movera_rider/features/auth/application/phone_country_default.dart';
import 'package:movera_rider/features/auth/domain/phone_country.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

/// What [ContactChangePage] changes.
enum ContactKind { phone, email }

/// The rider's `POST` (path, body) → answer.
typedef ContactPost =
    Future<Map<String, dynamic>> Function(
      String path,
      Map<String, dynamic> body,
    );

/// Decision driver-g1 (owner 2026-11-02, "same flow for riders"): the rider
/// changes the phone number or e-mail in the app: the new value → a code
/// sent to it → saved (contract v0.18.14 `deepFix1.accountChange`:
/// `POST /account/phone/change` → `/account/phone/verify`,
/// `POST /account/email/change` → `/account/email/verify`).
///
/// G30 (contract v0.18.76 / v0.18.77 `contract.json#emailVerified`): the
/// e-mail start answers `delivery`; only `sent` means a code went out (Rule
/// 35). Anything else (`pending_provider`, or no `delivery` from an older
/// server) shows `texts.codeNotSentYet` and no code field. With
/// [verifyCurrent] the page checks the rider's own current address.
class ContactChangePage extends StatefulWidget {
  const ContactChangePage({
    super.key,
    required this.kind,
    required this.post,
    this.onSaved,
    this.verifyCurrent,
    this.currentPhone,
  });

  final ContactKind kind;
  final ContactPost post;

  /// G30 `emailVerified.verifyCurrent`: the rider's current, Not verified
  /// e-mail. The field is filled with it and read-only; "Change e-mail"
  /// switches to the normal change.
  final String? verifyCurrent;

  /// The account's number today: a new one written without a country code
  /// is of the same country (none known: the sign-in page's country).
  final String? currentPhone;

  /// Told after the server saved it (the account is read again).
  final Future<void> Function()? onSaved;

  @override
  State<ContactChangePage> createState() => _ContactChangePageState();
}

class _ContactChangePageState extends State<ContactChangePage> {
  final _value = TextEditingController();
  final _code = TextEditingController();
  String? _challenge;

  /// The new number as it was sent, in international form.
  String? _number;
  String? _error;
  bool _busy = false;

  /// G30: the last e-mail start was not sent (`delivery` not `sent`).
  bool _notSent = false;

  /// G30: checking the current address (until "Change e-mail" is tapped).
  late bool _verifyCurrent;

  bool get _phone => widget.kind == ContactKind.phone;

  @override
  void initState() {
    super.initState();
    final current = widget.verifyCurrent?.trim() ?? '';
    _verifyCurrent = !_phone && current.isNotEmpty;
    if (_verifyCurrent) _value.text = current;
    if (_phone && _accountCountry == null) unawaited(_loadCountry());
  }

  void _changeInstead() => setState(() {
    _verifyCurrent = false;
    _notSent = false;
    _error = null;
    _value.clear();
  });

  @override
  void dispose() {
    _value.dispose();
    _code.dispose();
    super.dispose();
  }

  String _message(Object error) {
    final l10n = context.l10n;
    if (error is ApiError) {
      switch (error.detail) {
        case 'phone_taken':
          return l10n.contactPhoneTaken;
        case 'invalid_phone':
          return l10n.invalidMobileNumber;
        case 'email_taken':
          return l10n.contactEmailTaken;
        case 'invalid_otp_code' || 'invalid_otp':
          return l10n.errWrongCode;
        case 'otp_expired' ||
            'invalid_otp_session' ||
            'invalid_email_challenge':
          return l10n.codeExpired;
        case 'reauth_required':
          return l10n.contactReauthRequired;
        case 'change_too_many':
          return l10n.contactChangeTooMany;
        // v0.18.165 (owner 2026-11-25 "Mail 90 s"): a new code for the same
        // address only after the server's wait (Retry-After).
        // P1 step 2d (3): 5 wrong codes this hour (on the code itself, or on a
        // new start the server refuses) shows the same wait text.
        case 'otp_resend_too_soon' || 'otp_too_many_attempts':
          final wait = error.retryAfter;
          return wait == null || wait <= Duration.zero
              ? l10n.errTooManyWait
              : l10n.errTooManyIn(authWaitText(wait));
      }
    }
    if (riderErrorKind(error) == RiderErrorKind.offline) return l10n.errOffline;
    return l10n.contactChangeFailed;
  }

  Future<void> _run(Future<void> Function() step) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await step();
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The country of a number written without its code: the account's own,
  /// else the sign-in page's (the device's region, then the saved place).
  late PhoneCountry _country = _accountCountry ?? initialPhoneCountry();

  PhoneCountry? get _accountCountry {
    final current = widget.currentPhone?.trim() ?? '';
    return current.startsWith('+')
        ? PhoneCountries.ofInternational(current.substring(1))
        : null;
  }

  Future<void> _loadCountry() async {
    final country = await defaultPhoneCountry();
    if (mounted) _country = country;
  }

  Future<void> _send() => _run(() async {
    final value = _value.text.trim();
    if (value.isEmpty) return;
    if (_phone) {
      // As the sign-in page: cleaned, and checked before it goes out.
      _number = phoneNumberFromField(value, _country);
      if (_number == null) {
        setState(() => _error = context.l10n.invalidMobileNumber);
        return;
      }
    }
    final answer = await widget.post(
      _phone ? '/api/v1/account/phone/change' : '/api/v1/account/email/change',
      _phone ? {'phone': _number} : {'email': value},
    );
    if (!mounted) return;
    // G30 (Rule 35): only `delivery: sent` means a code went out.
    if (!_phone && answer['delivery'] != 'sent') {
      setState(() => _notSent = true);
      return;
    }
    final id = _phone ? answer['sessionId'] : answer['challengeId'];
    setState(() {
      _notSent = false;
      _challenge = '$id';
    });
  });

  Future<void> _verify() => _run(() async {
    final challenge = _challenge;
    final code = _code.text.trim();
    if (challenge == null || code.isEmpty) return;
    try {
      await widget.post(
        _phone
            ? '/api/v1/account/phone/verify'
            : '/api/v1/account/email/verify',
        _phone
            ? {'phone': _number, 'sessionId': challenge, 'code': code}
            : {'challengeId': challenge, 'code': code},
      );
    } catch (_) {
      _code.clear();
      rethrow;
    }
    try {
      await widget.onSaved?.call();
    } catch (_) {
      // Saved / kept as it is: the next read shows the server's state.
    }
    if (!mounted) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _phone
              ? l10n.contactPhoneSaved
              : _verifyCurrent
              ? l10n.contactEmailVerifiedDone
              : l10n.contactEmailSaved,
        ),
      ),
    );
    Navigator.of(context).maybePop();
  });

  static const _line = UnderlineInputBorder(
    borderSide: BorderSide(color: RiderLook.fieldFrame, width: 2),
  );
  static const _lines = InputDecoration(
    labelStyle: TextStyle(color: RiderPlain.words),
    enabledBorder: _line,
    focusedBorder: _line,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sent = _challenge != null;
    // The blue stands behind the clock and the bar; the page scrolls below.
    return RiderBlueTop(
      coverStatusBar: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          foregroundColor: RiderLook.ink,
          systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
          ),
          titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: RiderLook.ink,
          ),
          title: Text(
            _phone
                ? l10n.contactChangePhone
                : _verifyCurrent
                ? l10n.contactVerifyEmail
                : l10n.contactChangeEmail,
          ),
        ),
        body: SafeArea(
          child: PullEndRoom(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    keyboardAppearance: MoveraKeyboard.appearance,
                    autocorrect: MoveraKeyboard.autocorrect,
                    enableSuggestions: MoveraKeyboard.enableSuggestions,
                    textInputAction: MoveraKeyboard.action,
                    key: const ValueKey('contact-value'),
                    controller: _value,
                    enabled: !sent && !_busy,
                    readOnly: _verifyCurrent,
                    style: const TextStyle(fontSize: 16),
                    keyboardType: _phone
                        ? TextInputType.phone
                        : TextInputType.emailAddress,
                    decoration: _lines.copyWith(
                      labelText: _phone
                          ? l10n.contactNewPhone
                          : _verifyCurrent
                          ? l10n.email
                          : l10n.contactNewEmail,
                    ),
                  ),
                  if (_verifyCurrent && !sent)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('contact-change-instead'),
                        onPressed: _busy ? null : _changeInstead,
                        child: Text(l10n.contactChangeEmail),
                      ),
                    ),
                  if (_notSent && !sent) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.contactCodeNotSentYet,
                      key: const ValueKey('contact-not-sent'),
                    ),
                  ],
                  if (sent) ...[
                    const SizedBox(height: 12),
                    Text(
                      _phone
                          ? l10n.contactCodeSentPhone
                          : l10n.contactCodeSentTo(_value.text.trim()),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      keyboardAppearance: MoveraKeyboard.appearance,
                      autocorrect: MoveraKeyboard.autocorrect,
                      enableSuggestions: MoveraKeyboard.enableSuggestions,
                      textInputAction: MoveraKeyboard.action,
                      key: const ValueKey('contact-code'),
                      controller: _code,
                      enabled: !_busy,
                      style: const TextStyle(fontSize: 16),
                      keyboardType: TextInputType.number,
                      decoration: _lines.copyWith(labelText: l10n.contactCode),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      key: const ValueKey('contact-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const ValueKey('contact-submit'),
                    style: riderRoundButtonStyle(height: 40, fontSize: 14),
                    onPressed: _busy ? null : (sent ? _verify : _send),
                    child: Text(sent ? l10n.contactSave : l10n.contactSendCode),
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

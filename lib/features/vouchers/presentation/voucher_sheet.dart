import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/auth/application/auth_error_message.dart';
import 'package:movera_rider/features/vouchers/application/voucher_controller.dart';
import 'package:movera_rider/features/vouchers/application/voucher_wiring.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

const Color _ink = RiderLook.ink;
const Color _red = Color(0xFFD92D20);
const Color _green = Color(0xFF12A150);

TextStyle _text(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _ink,
}) =>
    moveraFont(fontSize: size, fontWeight: weight, color: color, height: 1.25);

/// Payment screens D-V (owner 2026-12-17): "Add voucher code" → this sheet:
/// one code field and "Add"; errors under the field; on success "{amount}
/// added to Movera credit." and the host refreshes its credit line. Answers
/// true when a code was credited.
class VoucherSheet extends StatefulWidget {
  const VoucherSheet({super.key, required this.controller});

  final VoucherController controller;

  static Future<bool> show(
    BuildContext context, {
    required VoucherController Function() controller,
  }) async {
    var credited = false;
    await MoveraSheet.show<void>(
      context: context,
      builder: (_) => RiderSheetBody(
        child: MoveraSheet(
          color: Colors.transparent,
          child: _OwnedController(
            create: controller,
            builder: (c) {
              c.addListener(() => credited = c.stage == VoucherStage.added);
              return VoucherSheet(controller: c);
            },
          ),
        ),
      ),
    );
    return credited;
  }

  @override
  State<VoucherSheet> createState() => _VoucherSheetState();
}

/// Creates the controller with the sheet and disposes it with the sheet.
class _OwnedController extends StatefulWidget {
  const _OwnedController({required this.create, required this.builder});

  final VoucherController Function() create;
  final Widget Function(VoucherController controller) builder;

  @override
  State<_OwnedController> createState() => _OwnedControllerState();
}

class _OwnedControllerState extends State<_OwnedController> {
  late final VoucherController _controller = widget.create();
  late final Widget _child = widget.builder(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _child;
}

class _VoucherSheetState extends State<VoucherSheet> {
  VoucherController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  String? _error(AppLocalizations l10n) => switch (_c.reason) {
    'voucher_invalid' => l10n.voucherInvalid,
    'voucher_expired' => l10n.voucherExpired,
    'voucher_used' => l10n.voucherUsed,
    'too_many' => _tooMany(l10n),
    'network' => l10n.voucherNetwork,
    _ => null,
  };

  /// L-VOUCHER-WRONG-CODES: the server stopped the tries for a while.
  String _tooMany(AppLocalizations l10n) {
    final wait = _c.retryAfter;
    if (wait == null || wait <= Duration.zero) return l10n.errTooManyWait;
    if (wait > const Duration(hours: 1)) return l10n.workEmailTooManyWrong;
    return l10n.errTooManyIn(authWaitText(wait));
  }

  static OutlineInputBorder _line(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: color, width: 2),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _error(l10n);
    final credited = _c.credited;
    final added = _c.stage == VoucherStage.added && credited != null;
    return SafeArea(
      key: const ValueKey('voucher-sheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.voucherSheetTitle,
                    style: _text(24, weight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  key: const ValueKey('voucher-close'),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded, color: _ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Once a code is typed the field's name is no longer drawn; a screen
            // reader still says it.
            MergeSemantics(
              child: Semantics(
                label: _c.code.isEmpty ? null : l10n.voucherCodeField,
                child: TextField(
                  keyboardAppearance: MoveraKeyboard.appearance,
                  autocorrect: MoveraKeyboard.autocorrect,
                  enableSuggestions: MoveraKeyboard.enableSuggestions,
                  textInputAction: MoveraKeyboard.action,
                  key: const ValueKey('voucher-field'),
                  autofocus: true,
                  enabled: !added,
                  onChanged: _c.codeChanged,
                  onSubmitted: (_) => _c.submit(),
                  textCapitalization: TextCapitalization.characters,
                  // The server's codePattern: A–Z, 0–9 and "-", at most 24.
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: _text(17),
                  decoration: InputDecoration(
                    // The name stands in the empty field, not on its line.
                    hintText: l10n.voucherCodeField,
                    hintStyle: _text(16, color: const Color(0xFF6E6E73)),
                    filled: true,
                    fillColor: RiderLook.card,
                    border: _line(RiderLook.card),
                    enabledBorder: _line(RiderLook.card),
                    disabledBorder: _line(RiderLook.card),
                    focusedBorder: _line(RiderLook.fieldFrame),
                  ),
                ),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  key: const ValueKey('voucher-error'),
                  style: _text(14, color: _red),
                ),
              ),
            if (added)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  key: const ValueKey('voucher-success'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_rounded, size: 20, color: _green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.voucherAdded(formatMoney(credited)),
                        style: _text(15),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            ButtonMinHeight(
              height: 52,
              child: FilledButton(
                key: const ValueKey('voucher-add'),
                onPressed: _c.canSubmit ? _c.submit : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  disabledBackgroundColor: _c.stage == VoucherStage.submitting
                      ? _ink
                      : RiderTripLook.closed,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: RiderTripLook.closedWords,
                  shape: const StadiumBorder(),
                ),
                child: _c.stage == VoucherStage.submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        l10n.voucherAdd,
                        style: _text(
                          17,
                          weight: FontWeight.w600,
                          color: _c.canSubmit
                              ? Colors.white
                              : RiderTripLook.closedWords,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Payment screens D-V: "Add voucher code" of both hosts. [onCredited] runs
/// after a code was credited (the ride sheet reads the ride's balance
/// again). True when a code was credited.
Future<bool> openAppVoucherSheet(
  BuildContext context, {
  Future<void> Function()? onCredited,
}) => VoucherSheet.show(
  context,
  controller: () => appVoucherController(onCredited: onCredited ?? () async {}),
);

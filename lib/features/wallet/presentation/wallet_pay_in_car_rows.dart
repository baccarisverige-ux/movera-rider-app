import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ride_choice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';

const _ink = Color(0xFF11181D);
const _muted = Color(0xFF5C656C);
const _line = Color(0xFFE6E8E7);

TextStyle _style(double size, {FontWeight w = FontWeight.w500, Color? c}) =>
    GoogleFonts.poppins(fontSize: size, fontWeight: w, color: c ?? _ink);

BoxDecoration _rowBox() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: _line),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ],
);

/// Owner 2026-12-09: "Use Movera balance on this ride" under the card.
/// iOS style: black track ON, grey OFF. Locked ON with a debt.
class WalletUseBalanceRow extends StatelessWidget {
  const WalletUseBalanceRow({
    super.key,
    required this.choice,
    required this.balance,
  });

  final WalletRideChoice choice;

  /// The shown balance (negative = a debt).
  final Money balance;

  @override
  Widget build(BuildContext context) {
    final minor = balance.amountMinor;
    final locked = WalletRideChoice.lockedOn(minor);
    return ListenableBuilder(
      listenable: choice,
      builder: (context, _) => Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
        decoration: _rowBox(),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.walletUseBalanceOnRide,
                    style: _style(14, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    locked
                        ? context.l10n.walletUseBalanceLockedSub(
                            formatMoney(Money(-minor, balance.currency)),
                          )
                        : context.l10n.walletUseBalanceOnRideSub,
                    style: _style(11.5, w: FontWeight.w400, c: _muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              label: context.l10n.walletUseBalanceOnRide,
              child: CupertinoSwitch(
                value: choice.shownOn(minor),
                activeTrackColor: Colors.black,
                inactiveTrackColor: const Color(0xFFE3E5E8),
                onChanged: locked
                    ? null
                    : (value) => choice.set(value, balanceMinor: minor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Owner 2026-12-09: "Add voucher code": the amount goes to the wallet.
class WalletVoucherRow extends StatefulWidget {
  const WalletVoucherRow({
    super.key,
    required this.redeemer,
    required this.currency,
    required this.onCredited,
  });

  final VoucherRedeemer redeemer;
  final String currency;

  /// A redeemed code (its new balance when the server sent one).
  final ValueChanged<VoucherCredited> onCredited;

  @override
  State<WalletVoucherRow> createState() => _WalletVoucherRowState();
}

class _WalletVoucherRowState extends State<WalletVoucherRow> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    VoucherOutcome outcome;
    try {
      outcome = await widget.redeemer.redeem(code, currency: widget.currency);
    } catch (_) {
      outcome = const VoucherFailed();
    }
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _error = switch (outcome) {
        VoucherCredited() => null,
        VoucherInvalid() => l10n.walletVoucherInvalid,
        VoucherUsed() => l10n.walletVoucherUsed,
        VoucherExpired() => l10n.walletVoucherExpired,
        VoucherFailed() => l10n.walletVoucherFailed,
      };
    });
    if (outcome is VoucherCredited) {
      _code.clear();
      widget.onCredited(outcome);
      final amount = formatMoney(outcome.amount);
      MoveraToast.show(
        context,
        outcome.alreadyRedeemed
            ? l10n.walletVoucherAlreadyAdded(amount)
            : l10n.walletVoucherAdded(amount),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: _rowBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.confirmation_number_outlined, color: _ink),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _code,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _add(),
                  style: _style(14),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: context.l10n.walletVoucherLabel,
                    hintStyle: _style(14, w: FontWeight.w400, c: _muted),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 40,
                child: FilledButton(
                  onPressed: _busy ? null : _add,
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          context.l10n.walletVoucherAdd,
                          style: _style(
                            13,
                            w: FontWeight.w700,
                            c: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(34, 6, 0, 2),
              child: Text(
                _error!,
                style: _style(12, c: const Color(0xFFB3261E)),
              ),
            ),
        ],
      ),
    );
  }
}

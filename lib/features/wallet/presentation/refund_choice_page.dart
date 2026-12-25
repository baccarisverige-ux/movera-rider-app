import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_look.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

const Color _ink = RiderLook.ink;
const Color _muted = Color(0xFF5C656C);

TextStyle _style(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = _ink,
  double? height,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
);

/// BQ-V39 (contract.json#debtModel.refunds, owner Q-M4
/// decisions/session-2026-11-06.md:1102): where a refund goes. Only the
/// server's `choices` are offered (SE: wallet, Swish, bank; elsewhere:
/// wallet, bank); a card refund (destination card, Fable security C1) has
/// nothing to choose and never opens this page. The amount is the server's, in its currency's decimals.
///
/// Pops with the chosen [RiderRefund] after a choice, `true` when the
/// refund turned out to be no longer waiting (re-read the list), or null
/// when the rider went back.
class RefundChoicePage extends StatefulWidget {
  const RefundChoicePage({
    super.key,
    required this.refund,
    required this.repository,
  });

  final RiderRefund refund;
  final RiderRefundsRepository repository;

  @override
  State<RefundChoicePage> createState() => _RefundChoicePageState();
}

class _RefundChoicePageState extends State<RefundChoicePage> {
  RefundChoice? _choice;
  bool _sending = false;
  bool _checked = false;
  String? _error;

  final _phone = TextEditingController();
  final _clearing = TextEditingController();
  final _account = TextEditingController();
  final _iban = TextEditingController();
  final _bic = TextEditingController();
  final _holder = TextEditingController();

  RiderRefund get _refund => widget.refund;

  @override
  void dispose() {
    for (final c in [_phone, _clearing, _account, _iban, _bic, _holder]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _digits(String raw) => raw.replaceAll(RegExp(r'[\s-]'), '');

  bool get _phoneOk =>
      RefundDestinationChoice.swishPhone.hasMatch(_phone.text.trim());
  bool get _clearingOk =>
      RefundDestinationChoice.clearingNumber.hasMatch(_digits(_clearing.text));
  bool get _accountOk =>
      RefundDestinationChoice.accountNumber.hasMatch(_digits(_account.text));
  bool get _ibanOk => RefundDestinationChoice.validIban(_iban.text);
  bool get _bicOk {
    final bic = _bic.text.trim().toUpperCase();
    return bic.isEmpty || RefundDestinationChoice.bic.hasMatch(bic);
  }

  bool get _holderOk => RefundDestinationChoice.validHolder(_holder.text);

  /// The body to send, or null while a field is not in the contract's format.
  RefundDestinationChoice? _command() {
    switch (_choice) {
      case null:
        return null;
      case RefundChoice.wallet:
        return const RefundDestinationChoice.wallet();
      case RefundChoice.swish:
        return _phoneOk
            ? RefundDestinationChoice.swish(phone: _phone.text.trim())
            : null;
      case RefundChoice.bank:
        if (_refund.swedishBank) {
          return _clearingOk && _accountOk && _holderOk
              ? RefundDestinationChoice.swedishBank(
                  clearingNumber: _digits(_clearing.text),
                  accountNumber: _digits(_account.text),
                  holderName: _holder.text.trim(),
                )
              : null;
        }
        return _ibanOk && _bicOk && _holderOk
            ? RefundDestinationChoice.iban(
                iban: _iban.text.trim(),
                bic: _bic.text.trim().toUpperCase(),
                holderName: _holder.text.trim(),
              )
            : null;
    }
  }

  void _pick(RefundChoice choice) {
    if (_sending) return;
    setState(() {
      _choice = choice;
      _checked = false;
      _error = null;
    });
  }

  Future<void> _send() async {
    final command = _command();
    if (command == null) {
      setState(() => _checked = true);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final done = await widget.repository.choose(_refund.refundId, command);
      if (!mounted) return;
      final amount = formatMoneyFull(done.amount);
      MoveraToast.show(
        context,
        done.destination == RefundChoice.wallet.wire
            ? context.l10n.refundSentToWallet(amount)
            : context.l10n.refundPayoutPending(amount),
      );
      Navigator.of(context).pop(done);
    } on ApiError catch (error) {
      if (!mounted) return;
      AppLog.warning(
        'refund.destination_failed',
        extra: {
          'code': error.code,
          'reason': error.reason ?? '',
          'status': error.statusCode ?? 0,
        },
      );
      final reason = error.reason;
      if (reason == 'destination_chosen' || error.statusCode == 409) {
        MoveraToast.show(context, context.l10n.refundAlreadyChosen);
        Navigator.of(context).pop(true);
        return;
      }
      if (reason == 'refund_not_found' || error.statusCode == 404) {
        MoveraToast.show(context, context.l10n.refundNotWaiting);
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _sending = false;
        _error = reason == 'method_not_available'
            ? context.l10n.refundChoiceUnavailable
            : reason == 'bank_details_invalid' ||
                  error.code == 'invalid_request' ||
                  error.statusCode == 400
            ? context.l10n.refundDetailsInvalid
            : context.l10n.refundSendFailed;
      });
    } catch (error) {
      if (!mounted) return;
      AppLog.warning(
        'refund.destination_failed',
        extra: {'error': '${error.runtimeType}'},
      );
      setState(() {
        _sending = false;
        _error = context.l10n.refundSendFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: Colors.white,
      body: RiderFixedTopPage(
        title: l.refundChoiceTitle,
        backLabel: l.back,
        onBack: () => Navigator.of(context).maybePop(),
        child: SingleChildScrollView(
          // The page slides under the top.
          padding: EdgeInsets.only(
            top: RiderFixedTopPage.over(context) + 23,
            bottom: 30,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RefundAmountCard(
                label: l.refundAmount,
                amount: formatMoneyFull(_refund.amount),
                amountKey: const ValueKey('refund-choice-amount'),
                reason: _refund.reason.trim(),
              ),
              const SizedBox(height: 34 / 3),
              for (final choice in _refund.choices) ...[
                _option(choice),
                if (_choice == choice) _fields(choice),
              ],
              if (_error != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Text(
                    _error!,
                    key: const ValueKey('refund-choice-error'),
                    style: _style(13, color: RiderPlain.red),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      // Pinned under the list, so the button stays in sight while the
      // keyboard and the bank fields take the screen.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: ButtonMinHeight(
            height: 52,
            child: FilledButton(
              key: const ValueKey('refund-choice-send'),
              onPressed: _choice == null || _sending ? null : _send,
              style: FilledButton.styleFrom(
                backgroundColor: RiderLook.ink,
                // Black while it sends, grey until something is chosen.
                disabledBackgroundColor: _sending
                    ? RiderLook.ink
                    : RiderPlain.off,
                shape: const StadiumBorder(),
              ),
              child: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _error == l.refundSendFailed
                          ? l.tryAgain
                          : l.refundChoiceSend,
                      style: _style(
                        49 / 3,
                        weight: FontWeight.w600,
                        color: _choice == null
                            ? RiderPlain.offWords
                            : Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _option(RefundChoice choice) {
    final l = context.l10n;
    final (title, detail) = switch (choice) {
      RefundChoice.wallet => (l.moveraWallet, l.refundWalletBody),
      RefundChoice.swish => ('Swish', l.refundChoiceSwishDetail),
      RefundChoice.bank => (l.refundChoiceBank, l.refundChoiceBankDetail),
    };
    final selected = _choice == choice;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey('refund-choice-${choice.wire}'),
        onTap: () => _pick(choice),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: RiderLook.side),
          child: RefundChoiceRow(
            choice: choice,
            title: title,
            detail: detail,
            selected: selected,
            line: !selected || choice == RefundChoice.wallet,
          ),
        ),
      ),
    );
  }

  static OutlineInputBorder _frame(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    required bool ok,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        keyboardAppearance: MoveraKeyboard.appearance,
        autocorrect: MoveraKeyboard.autocorrect,
        enableSuggestions: MoveraKeyboard.enableSuggestions,
        textInputAction: MoveraKeyboard.action,
        key: ValueKey(key),
        controller: controller,
        enabled: !_sending,
        keyboardType: keyboard,
        textCapitalization: caps,
        onChanged: (_) {
          if (_checked || _error != null) {
            setState(() => _error = null);
          }
        },
        decoration: InputDecoration(
          labelText: label,
          errorText: _checked && !ok ? context.l10n.refundFieldInvalid : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: _frame(RiderLook.fieldFrame),
          disabledBorder: _frame(RiderLook.fieldFrame),
          focusedBorder: _frame(RiderLook.ink, 2),
        ),
      ),
    );
  }

  Widget _fields(RefundChoice choice) {
    final l = context.l10n;
    final children = switch (choice) {
      RefundChoice.wallet => const <Widget>[],
      RefundChoice.swish => [
        _field(
          'refund-swish-phone',
          _phone,
          l.refundSwishPhone,
          ok: _phoneOk,
          keyboard: TextInputType.phone,
        ),
      ],
      RefundChoice.bank when _refund.swedishBank => [
        _field(
          'refund-clearing',
          _clearing,
          l.refundClearingNumber,
          ok: _clearingOk,
          keyboard: TextInputType.number,
        ),
        _field(
          'refund-account',
          _account,
          l.refundAccountNumber,
          ok: _accountOk,
          keyboard: TextInputType.number,
        ),
        _field(
          'refund-holder',
          _holder,
          l.refundHolderName,
          ok: _holderOk,
          caps: TextCapitalization.words,
        ),
      ],
      RefundChoice.bank => [
        _field(
          'refund-iban',
          _iban,
          l.refundIban,
          ok: _ibanOk,
          caps: TextCapitalization.characters,
        ),
        _field(
          'refund-bic',
          _bic,
          l.refundBic,
          ok: _bicOk,
          caps: TextCapitalization.characters,
        ),
        _field(
          'refund-holder',
          _holder,
          l.refundHolderName,
          ok: _holderOk,
          caps: TextCapitalization.words,
        ),
      ],
    };
    if (children.isEmpty) return const SizedBox.shrink();
    // The thin line of the choice stands under its fields.
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: RiderLook.side),
      padding: const EdgeInsets.only(bottom: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: RiderLineRow.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// BQ-V39: the Wallet screen's "Refund waiting" card, one row per refund
/// that waits for the rider's choice (GET /rider/refunds). Nothing shows
/// when none waits or the refunds API is not served on this build.
///
/// Fable security C1 (contract.json#cardPayments.refundDestinationCard): a
/// refund with destination card goes back to the card. It shows as a plain
/// row (amount + the contract's text), never as a "choose where" row, and
/// never opens [RefundChoicePage].
class RefundsWaitingCard extends StatefulWidget {
  const RefundsWaitingCard({
    super.key,
    this.repository,
    this.refreshToken = 0,
    this.onChanged,
    this.onCardRefunds,
    this.initial,
    this.onRead,
  });

  final RiderRefundsRepository? repository;

  /// Job C9: what an earlier read in this app run found; shown at once,
  /// then corrected in place by this read.
  final RefundRows? initial;

  /// Job C9: after each read, what it found; null when it failed or there
  /// is no server to ask.
  final ValueChanged<RefundRows?>? onRead;

  /// Job 13: given, the card refunds Stripe has sent go to the host (its row
  /// under Movera credit) and no box is drawn for any card refund here. One
  /// read for both.
  final ValueChanged<List<RiderRefund>>? onCardRefunds;

  /// A new value reads the refunds again (the Wallet's FLOW-17 token).
  final int refreshToken;

  /// Called after a choice (a wallet choice changes the balance).
  final VoidCallback? onChanged;

  @override
  State<RefundsWaitingCard> createState() => _RefundsWaitingCardState();
}

class _RefundsWaitingCardState extends State<RefundsWaitingCard> {
  late final RiderRefundsRepository _repo =
      widget.repository ?? RiderRefundsRepository();
  List<RiderRefund> _waiting = const [];
  List<RiderRefund> _toCard = const [];
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    final known = widget.initial;
    if (known != null) {
      _waiting = known.waiting;
      _toCard = widget.onCardRefunds == null ? known.toCard : const [];
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant RefundsWaitingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _load();
  }

  Future<void> _load() async {
    if (!_repo.available) {
      widget.onRead?.call(null);
      return;
    }
    final read = ++_reads;
    try {
      final rows = await _repo.walletRows();
      if (mounted && read == _reads) {
        final host = widget.onCardRefunds;
        setState(() {
          _waiting = rows.waiting;
          _toCard = host == null ? rows.toCard : const [];
        });
        host?.call(rows.refunded);
        widget.onRead?.call(rows);
      }
    } catch (error) {
      AppLog.warning(
        'refund.list_failed',
        extra: {'error': '${error.runtimeType}'},
      );
      if (mounted && read == _reads) widget.onRead?.call(null);
    }
  }

  Future<void> _open(RiderRefund refund) async {
    // C1: a card refund has nothing to choose (the server answers 409).
    if (refund.toCard || !refund.waiting) return;
    final result = await Navigator.of(context).push<Object?>(
      RightToLeftTransition(
        RefundChoicePage(refund: refund, repository: _repo),
      ),
    );
    if (result == null || !mounted) return;
    await _load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_waiting.isEmpty && _toCard.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        children: [
          for (final refund in _waiting)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: RiderLook.blueFill,
                borderRadius: BorderRadius.circular(RiderLook.cardRadius),
                child: InkWell(
                  key: ValueKey('refund-waiting-${refund.refundId}'),
                  borderRadius: BorderRadius.circular(RiderLook.cardRadius),
                  onTap: () => _open(refund),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(
                      children: [
                        RiderIconSpot.sticker(
                          RiderSticker.cash,
                          box: 24,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.refundWaitingTitle,
                                style: _style(15, weight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l.refundWaitingBody(
                                  formatMoneyFull(refund.amount),
                                ),
                                style: _style(
                                  12.5,
                                  weight: FontWeight.w400,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: _ink),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          for (final refund in _toCard) _CardRefundRow(refund: refund),
        ],
      ),
    );
  }
}

/// C1: a refund that goes back to the card. Information only: no tap, no
/// chevron, no choice.
class _CardRefundRow extends StatelessWidget {
  const _CardRefundRow({required this.refund});

  final RiderRefund refund;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('refund-card-${refund.refundId}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: RiderLook.blueFill,
          borderRadius: BorderRadius.circular(RiderLook.cardRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              RiderIconSpot.sticker(RiderSticker.card, box: 24, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatMoneyFull(refund.amount),
                      style: _style(15, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.refundToCard,
                      style: _style(
                        12.5,
                        weight: FontWeight.w400,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

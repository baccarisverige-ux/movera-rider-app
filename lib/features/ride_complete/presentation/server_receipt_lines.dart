import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_complete/presentation/not_paid_yet_row.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// The receipt's extra lines under the trip details.
class ServerReceiptLines extends StatefulWidget {
  const ServerReceiptLines({
    super.key,
    required this.rideId,
    this.loader,
    this.reload,
    this.showEndedEarly = true,
    this.showTotal = false,
  });

  /// History (live sweep M-11): the receipt's total comes first, under a
  /// "Receipt" heading.
  final bool showTotal;

  final String rideId;
  final Future<ServerReceipt?> Function(String rideId)? loader;

  /// After Wallet: reads the receipt again where [loader] only hands over
  /// one that was read before. Null: [loader] itself.
  final VoidCallback? reload;

  /// False when the details already say the trip ended early.
  final bool showEndedEarly;

  @override
  State<ServerReceiptLines> createState() => _ServerReceiptLinesState();
}

class _ServerReceiptLinesState extends State<ServerReceiptLines> {
  ServerReceipt? _receipt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final receipt = await (widget.loader ?? ServerReceipt.load)(widget.rideId);
    if (!mounted || receipt == null) return;
    setState(() => _receipt = receipt);
  }

  /// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit.labels`,
  /// tax labels 2026-12-11): the receipt is in the driver's name and reads
  /// "Fare incl. VAT" (the full fare, `Receipt.total`), "Movera promotion"
  /// −credit (the receipt's discount line paid by Movera), the wallet part
  /// −Y on its own row (if any) and "Paid to driver" (`Receipt.cashPaid`),
  /// all the server's numbers. Under them the long label (`texts.ledgerLine`).
  /// Only when Movera paid a part of this trip; with
  /// `money.moveraCredit.enabled` OFF the receipt is today's.
  List<Widget> _moveraCreditLines(ServerReceipt receipt, Money credit) {
    final l10n = context.l10n;
    final total = receipt.total;
    // Plan job 3: on a card ride the last row is what the card paid.
    // Nothing when the server says that the card paid nothing.
    final byCard = receipt.cardPart != null;
    final paid = byCard ? receipt.cardAmount : receipt.cashPaid;
    if (total == null || (paid == null && !byCard)) return const [];
    final wallet = receipt.walletPaid;
    const green = Color(0xFF1E7F4F);
    return [
      _line(
        l10n.receiptFareInclVat,
        formatMoney(total),
        key: const ValueKey('receipt-fare-incl-vat'),
      ),
      _line(
        l10n.receiptMoveraPromotion,
        '−${formatMoney(credit)}',
        key: const ValueKey('receipt-movera-promotion'),
        color: green,
      ),
      if (wallet != null && wallet.amountMinor > 0)
        _line(
          l10n.moveraWallet,
          '−${formatMoney(wallet)}',
          key: const ValueKey('receipt-wallet-paid'),
        ),
      if (paid != null)
        _line(
          byCard
              ? cardMethodLabel(receipt.paymentMethod)
              : l10n.receiptPaidToDriver,
          formatMoney(paid),
          key: ValueKey(
            byCard ? 'receipt-paid-by-card' : 'receipt-paid-to-driver',
          ),
          strong: true,
        ),
      ..._notPaidYet(receipt),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          l10n.receiptMoveraPromotionNote(widget.rideId),
          key: const ValueKey('receipt-movera-note'),
          style: const TextStyle(fontSize: 12, color: RiderLook.muted),
        ),
      ),
    ];
  }

  /// No promotion: the wallet part, what the card or the car paid and what
  /// is not paid yet.
  List<Widget> _paidParts(ServerReceipt receipt) {
    final wallet = receipt.walletPart;
    final car = wallet == null ? null : receipt.carPaid;
    return [
      if (wallet != null)
        _line(
          context.l10n.moveraWallet,
          formatMoney(wallet),
          key: const ValueKey('receipt-wallet-paid'),
        ),
      if (receipt.cardRow case final card?)
        _line(
          cardMethodLabel(receipt.paymentMethod),
          formatMoney(card),
          key: const ValueKey('receipt-paid-by-card'),
        ),
      if (car != null)
        _line(
          context.l10n.receiptPaidToDriver,
          formatMoney(car),
          key: const ValueKey('receipt-paid-to-driver'),
        ),
      ..._notPaidYet(receipt),
    ];
  }

  List<Widget> _notPaidYet(ServerReceipt receipt) => [
    if (receipt.cardOpen case final open?)
      NotPaidYetRow(
        onReturn: widget.reload ?? _load,
        child: _line(
          context.l10n.receiptNotPaidYet,
          formatMoney(open),
          key: const ValueKey('receipt-not-paid'),
          strong: true,
        ),
      ),
  ];

  Widget _line(
    String label,
    String value, {
    Key? key,
    Color? color,
    bool strong = false,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: color ?? (strong ? null : RiderLook.muted),
              fontWeight: strong ? FontWeight.w700 : null,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 13,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    if (receipt == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    // Job 21: the part above the agreed price. It is in the total, so it
    // stands above it (the ride summary has its total further up).
    final longer = receipt.longerRide;
    final longerRide = longer == null
        ? null
        : _line(
            l10n.longRideLine,
            formatMoney(longer),
            key: const ValueKey('receipt-longer-ride'),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTotal) ...[
          Text(
            l10n.receiptHeading,
            key: const ValueKey('receipt-heading'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          ?longerRide,
          if (receipt.riderTotal case final total?)
            _line(
              l10n.total,
              formatMoney(total),
              key: const ValueKey('receipt-total'),
            ),
        ] else
          ?longerRide,
        // v0.18.209 (contract.json#moveraCredit.receiptNumber): printed on
        // the receipt when the server sent one (absent on older trips).
        if (receipt.receiptNumber case final number?)
          _line(
            l10n.receiptNumberLabel,
            number,
            key: const ValueKey('receipt-number'),
          ),
        if (receipt.moveraCredit case final credit?)
          ..._moveraCreditLines(receipt, credit)
        else
          ..._paidParts(receipt),
        if (receipt.endedEarly && widget.showEndedEarly)
          _line(
            l10n.endedEarly,
            receipt.endedBy == 'driver'
                ? l10n.receiptDriverEnded
                : l10n.receiptRiderEnded,
            key: const ValueKey('receipt-ended-early'),
          )
        else if (receipt.endedEarly)
          _line(
            l10n.endedEarlyReason,
            receipt.endedBy == 'driver'
                ? l10n.receiptDriverEnded
                : l10n.receiptRiderEnded,
            key: const ValueKey('receipt-ended-early'),
          ),
        if (receipt.debtIncluded case final debt?)
          _line(
            l10n.receiptDebtIncluded,
            formatMoney(debt),
            key: const ValueKey('receipt-debt'),
          ),
        // Fix job 0 (owner A2-2, contract 0.18.29 outstandingFee.receiptText):
        // the owed fee was added by itself to this trip; say so in words.
        if (receipt.debtIncluded != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.receiptDebtIncludedNote,
              key: const ValueKey('receipt-debt-note'),
              style: const TextStyle(fontSize: 12, color: RiderLook.muted),
            ),
          ),
        if (receipt.tip case final tip?)
          _line(
            l10n.receiptTip,
            formatMoney(tip),
            key: const ValueKey('receipt-tip'),
          ),
        if (receipt.refunded case final refunded?)
          _line(
            l10n.receiptRefunded,
            '−${formatMoney(refunded)}',
            key: const ValueKey('receipt-refunded'),
          ),
      ],
    );
  }
}

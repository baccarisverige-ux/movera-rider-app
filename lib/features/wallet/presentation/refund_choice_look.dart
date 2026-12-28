import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

/// The approved look of "Where should your refund go?" (ov-refund3.png):
/// the amount on the one grey card. Only the look; the page has the rest.
class RefundAmountCard extends StatelessWidget {
  const RefundAmountCard({
    super.key,
    required this.label,
    required this.amount,
    required this.reason,
    this.amountKey,
  });

  final String label;
  final String amount;

  /// Empty when the refund has none.
  final String reason;
  final Key? amountKey;

  @override
  Widget build(BuildContext context) => RiderGreyCard(
    margin: const EdgeInsets.symmetric(horizontal: 24),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40 / 3),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: RiderRow.subtitleStyle),
          Text(
            amount,
            key: amountKey,
            style: moveraFont(
              fontSize: 26,
              height: 104 / 78,
              fontWeight: FontWeight.w600,
              letterSpacing: -.5,
              color: RiderLook.ink,
            ),
          ),
          if (reason.isNotEmpty) Text(reason, style: RiderRow.subtitleStyle),
        ],
      ),
    ),
  );
}

/// One choice the server sent: a white row with its drawing and a ring.
class RefundChoiceRow extends StatelessWidget {
  const RefundChoiceRow({
    super.key,
    required this.choice,
    required this.title,
    required this.detail,
    required this.selected,
    this.line = true,
  });

  final RefundChoice choice;
  final String title;
  final String detail;
  final bool selected;

  /// The thin line under the row; not over the fields that belong to it.
  final bool line;

  String get _drawing => switch (choice) {
    RefundChoice.wallet => RiderSticker.wallet.asset,
    RefundChoice.swish => RiderSticker.phone.asset,
    RefundChoice.bank => RiderPlainDrawing.bank.asset,
  };

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 62),
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: line ? RiderLineRow.line : Colors.transparent,
        ),
      ),
    ),
    child: Row(
      children: [
        RiderSmallDrawing(_drawing, size: 92 / 3, room: 74 / 3),
        const SizedBox(width: 46 / 3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: moveraFont(
                  fontSize: 16,
                  letterSpacing: -.2,
                  color: RiderLook.ink,
                ),
              ),
              Text(detail, style: RiderRow.subtitleStyle),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _Ring(selected: selected),
      ],
    ),
  );
}

class _Ring extends StatelessWidget {
  const _Ring({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? RiderLook.blueText : null,
      // The empty ring is a little darker than in the picture: 3:1.
      border: selected
          ? null
          : Border.all(color: const Color(0xFF868C98), width: 2),
    ),
    child: selected
        ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
        : null,
  );
}

import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// Payment screens D-4b (owner 2026-12-17; contract.json#cardPayments
/// .walletAgreement.sheet): a small sheet with the agreement text and one
/// button, before the first Apple Pay / Google Pay ride and after every
/// version change. The body is the server's text, shown as received.
class WalletAgreementSheet extends StatelessWidget {
  const WalletAgreementSheet({
    super.key,
    required this.agreement,
    required this.onAgree,
  });

  final WalletAgreement agreement;
  final VoidCallback onAgree;

  /// true = "Agree and continue"; false = dismissed (swipe, tap outside,
  /// back).
  static Future<bool> show(BuildContext context, WalletAgreement agreement) =>
      MoveraSheet.show<bool>(
        context: context,
        builder: (sheetContext) => WalletAgreementSheet(
          agreement: agreement,
          onAgree: () => Navigator.of(sheetContext).pop(true),
        ),
      ).then((agreed) => agreed == true);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      key: const ValueKey('wallet-agreement-sheet'),
      color: Colors.white,
      borderRadius: RiderPlain.top,
      child: RiderSheetGround(
        radius: 26,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RiderSheetLine(below: 20),
                Text(
                  l10n.walletAgreementTitle,
                  style: paymentText(
                    22,
                    weight: FontWeight.w600,
                    color: RiderLook.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(
                      agreement.text,
                      key: const ValueKey('wallet-agreement-text'),
                      style: paymentText(
                        15,
                        color: RiderPlain.words,
                      ).copyWith(height: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ButtonMinHeight(
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('wallet-agreement-agree'),
                    onPressed: onAgree,
                    style: riderRoundButtonStyle(height: 52, fontSize: 16),
                    child: Text(
                      l10n.walletAgreementAgree,
                      style: paymentText(
                        16,
                        weight: FontWeight.w600,
                        color: Colors.white,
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

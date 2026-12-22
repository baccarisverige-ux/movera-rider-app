import 'package:flutter/material.dart';
import 'package:movera_rider/app/deferred_screens.dart';

/// "Not paid yet" on a receipt (contract 0.18.247 `cardOpen`). A tap opens
/// Wallet, where Pay now is; [onReturn] reads the receipt again after it.
class NotPaidYetRow extends StatelessWidget {
  const NotPaidYetRow({super.key, required this.child, required this.onReturn});

  final Widget child;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      key: const ValueKey('receipt-open-wallet'),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => walletAndPaymentsScreen()),
        );
        if (context.mounted) onReturn();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(child: child),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    ),
  );
}

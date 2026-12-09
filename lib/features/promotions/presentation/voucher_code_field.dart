import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// PROMOTIONS a4 (plan/PROMOTIONS-STEPS-S2.md P2/P3): the rider's voucher
/// code. A typed voucher always wins; removing it lets the best promotion
/// apply. The caller re-quotes on [onApply] / [onRemove] (b6). Not mounted
/// on Choose a ride yet.
class VoucherCodeField extends StatefulWidget {
  const VoucherCodeField({
    super.key,
    required this.enabled,
    required this.onApply,
    required this.onRemove,
    this.appliedCode,
  });

  /// Setting `promotions.enabled` of the rider's country (default OFF).
  final bool enabled;

  /// The code on the current quote, or null.
  final String? appliedCode;

  /// The typed code, trimmed and upper case; never empty.
  final ValueChanged<String> onApply;
  final VoidCallback onRemove;

  @override
  State<VoucherCodeField> createState() => _VoucherCodeFieldState();
}

class _VoucherCodeFieldState extends State<VoucherCodeField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final code = _controller.text.trim().toUpperCase();
    if (code.isEmpty) return;
    widget.onApply(code);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    final l10n = context.l10n;
    final applied = widget.appliedCode;
    if (applied != null) {
      return Row(
        children: [
          Expanded(child: Text(applied)),
          TextButton(
            onPressed: widget.onRemove,
            child: Text(l10n.voucherRemove),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: l10n.voucherCodeLabel),
            onSubmitted: (_) => _apply(),
          ),
        ),
        TextButton(onPressed: _apply, child: Text(l10n.voucherApply)),
      ],
    );
  }
}

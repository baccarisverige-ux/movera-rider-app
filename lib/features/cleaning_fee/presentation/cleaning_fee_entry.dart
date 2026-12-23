import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// The way in to the cleaning fee page (leading 2026-12-23 18:28: the page
/// opens only from a claim the server really sends). Reads GET
/// /rider/cleaning-claims once; one row per claim she can still act on
/// (Pay or I don't agree: approved, upheld); nothing at all while [on] is
/// false (the server is not asked), while the list is read, when it is
/// empty or when it fails. Its place on screen is the leading session's.
class CleaningFeeEntry extends StatefulWidget {
  const CleaningFeeEntry({
    super.key,
    required this.repository,
    required this.onOpen,
    this.on = false,
  });

  final CleaningFeeRepository repository;

  /// Opens the page of that claim.
  final void Function(CleaningFeeClaim claim) onOpen;

  /// The cleaning fee switch (OFF until it is switched on).
  final bool on;

  @override
  State<CleaningFeeEntry> createState() => _CleaningFeeEntryState();
}

class _CleaningFeeEntryState extends State<CleaningFeeEntry> {
  List<CleaningFeeClaim> _open = const [];

  @override
  void initState() {
    super.initState();
    if (widget.on) _read();
  }

  Future<void> _read() async {
    try {
      final all = await widget.repository.claims();
      if (!mounted) return;
      setState(() {
        _open = [
          for (final c in all)
            if (c.state == CleaningFeeState.approved ||
                c.state == CleaningFeeState.upheld)
              c,
        ];
      });
    } catch (error) {
      AppLog.warning('cleaning_fee.entry_read', extra: {'error': '$error'});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.on || _open.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final style = TextStyle(
      fontFamily: moveraFontFamily,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: const Color(0xFF1F1E1D),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in _open)
          KeyedSubtree(
            key: ValueKey('cleaning-fee-entry-${c.claimId}'),
            child: InkWell(
              key: const ValueKey('cleaning-fee-entry-row'),
              onTap: () => widget.onOpen(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(l10n.cleaningFeeTitle, style: style)),
                    Text(formatMoneyFull(c.amount), style: style),
                    const Icon(Icons.chevron_right, color: Color(0xFF8A8784)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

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
/// (Pay or I don't agree: approved, upheld), which opens its page; nothing
/// while the list is read, when it is empty or when it fails. No switch of
/// its own (leading 18:34, Q87): a zone that is off lists no claim.
/// An ended claim (paid, refused, disagreed, no answer) stays [keepEnded]
/// with its state and cannot be tapped: there is nothing to do on it.
/// In the Wallet tab, above the receipts (Q87).
class CleaningFeeEntry extends StatefulWidget {
  const CleaningFeeEntry({
    super.key,
    required this.repository,
    required this.onOpen,
    this.now = DateTime.now,
  });

  final CleaningFeeRepository repository;

  /// Opens the page of that claim.
  final void Function(CleaningFeeClaim claim) onOpen;

  final DateTime Function() now;

  /// How long an ended claim stays in the list (Q87: 30 days).
  static const keepEnded = Duration(days: 30);

  @override
  State<CleaningFeeEntry> createState() => _CleaningFeeEntryState();
}

class _CleaningFeeEntryState extends State<CleaningFeeEntry> {
  List<CleaningFeeClaim> _shown = const [];

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final all = await widget.repository.claims();
      if (!mounted) return;
      setState(() {
        final since = widget.now().toUtc().subtract(CleaningFeeEntry.keepEnded);
        _shown = [
          for (final c in all)
            if (_open(c) || _lastMoment(c).isAfter(since)) c,
        ];
      });
    } catch (error) {
      AppLog.warning('cleaning_fee.entry_read', extra: {'error': '$error'});
    }
  }

  static bool _open(CleaningFeeClaim c) =>
      c.state == CleaningFeeState.approved ||
      c.state == CleaningFeeState.upheld;

  /// When the claim last changed, as far as the list says.
  static DateTime _lastMoment(CleaningFeeClaim c) =>
      (c.paidAt ?? c.decidedAt ?? c.askedAt).toUtc();

  static String? _stateWords(AppLocalizations l10n, CleaningFeeState s) =>
      switch (s) {
        CleaningFeeState.paid => l10n.cleaningFeeStatePaid,
        CleaningFeeState.refused => l10n.cleaningFeeStateNoFee,
        CleaningFeeState.disagreed ||
        CleaningFeeState.noAnswer => l10n.cleaningFeeStateChecking,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    if (_shown.isEmpty) return const SizedBox.shrink();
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
        for (final c in _shown)
          KeyedSubtree(
            key: ValueKey('cleaning-fee-entry-${c.claimId}'),
            child: InkWell(
              key: const ValueKey('cleaning-fee-entry-row'),
              onTap: _open(c) ? () => widget.onOpen(c) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(l10n.cleaningFeeTitle, style: style)),
                    if (_stateWords(l10n, c.state) case final words?) ...[
                      Text(
                        words,
                        style: style.copyWith(
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF6B6865),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Text(formatMoneyFull(c.amount), style: style),
                    if (_open(c))
                      const Icon(Icons.chevron_right, color: Color(0xFF8A8784))
                    else
                      const SizedBox(width: 24),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

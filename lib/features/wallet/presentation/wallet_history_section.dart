import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_activity_scroll.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// The wallet history on the Wallet page (BQ-V41 = BQ-V20, owner G12 Q5
/// decisions/driver-g12.md:12 "rider app wallet history shows 'Credit from
/// Movera'"). Every line is the server's entry: its kind's label, its date
/// and its amount exactly as sent, in its currency's decimals (owner rule
/// R2: nothing is worked out on the phone). "Show more" reads the next page
/// with the server's cursor.
class WalletHistorySection extends StatefulWidget {
  const WalletHistorySection({
    super.key,
    required this.source,
    this.ownScroll = false,
  });

  final WalletHistorySource source;

  /// The rows alone, without [heading], in a list that scrolls by itself
  /// ([WalletActivityScroll]).
  final bool ownScroll;

  static Widget heading(AppLocalizations l10n) => Text(
    l10n.walletHistoryTitle,
    style: moveraFont(
      fontSize: 17,
      height: 22 / 17,
      letterSpacing: 0,
      fontWeight: FontWeight.w600,
      color: RiderLook.ink,
    ),
  );

  @override
  State<WalletHistorySection> createState() => _WalletHistorySectionState();
}

class _WalletHistorySectionState extends State<WalletHistorySection> {
  static const _ink = RiderLook.ink;
  static const _muted = RiderLook.muted;
  static const _line = RiderLook.line;

  final List<WalletHistoryEntry> _items = [];
  String? _next;
  bool _loading = true;
  bool _failed = false;
  bool _moreBusy = false;
  bool _moreFailed = false;

  @override
  void initState() {
    super.initState();
    _first();
  }

  @override
  void didUpdateWidget(WalletHistorySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source, widget.source)) _first();
  }

  Future<void> _first() async {
    setState(() {
      _loading = true;
      _failed = false;
      _moreFailed = false;
    });
    final source = widget.source;
    try {
      final page = await source.load();
      if (!mounted || !identical(source, widget.source)) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _next = page.nextCursor;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || !identical(source, widget.source)) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _next;
    if (cursor == null || _moreBusy) return;
    setState(() {
      _moreBusy = true;
      _moreFailed = false;
    });
    final source = widget.source;
    try {
      final page = await source.load(cursor: cursor);
      if (!mounted || !identical(source, widget.source)) return;
      setState(() {
        _items.addAll(page.items);
        _next = page.nextCursor;
        _moreBusy = false;
      });
    } catch (_) {
      if (!mounted || !identical(source, widget.source)) return;
      setState(() {
        _moreBusy = false;
        _moreFailed = true;
      });
    }
  }

  TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _ink,
  }) => moveraFont(fontSize: size, fontWeight: weight, color: color);

  /// The server's amount as sent: "+125,50 kr" in, "-12.345 DT" out.
  static String _amount(Money amount) {
    final shown = formatMoneyFull(amount);
    return amount.amountMinor > 0 ? '+$shown' : shown;
  }

  /// "14 Nov 2026, 11:00" in the app's language.
  static String _when(DateTime at) =>
      '${L10n.formatDate(at, 'yMMMd')}, ${L10n.formatTime(at)}';

  Widget _row(WalletHistoryEntry entry) {
    final l10n = context.l10n;
    return Padding(
      key: ValueKey('wallet-history-${entry.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  walletEntryLabel(entry.kind, l10n, at: entry.at),
                  style: _style(14, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  _when(entry.at.toLocal()),
                  style: _style(12, color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _amount(entry.amount),
            style: _style(
              14,
              weight: FontWeight.w700,
              color: entry.amount.amountMinor > 0
                  ? const Color(0xFF1B7F4B)
                  : _ink,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final Widget? body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else if (_failed) {
      body = MoveraEmptyState(
        drawing: RiderPlainDrawing.warning.asset,
        title: l10n.walletHistoryLoadFailed,
        message: l10n.walletHistoryLoadFailedBody,
        actionLabel: l10n.retry,
        onAction: _first,
        compact: true,
      );
    } else if (_items.isEmpty) {
      body = const _NoActivity(key: ValueKey('wallet-history-empty'));
    } else {
      body = null;
    }
    // The rows, then what follows them (the rows are built one by one).
    final after = [
      if (body == null && _moreFailed)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l10n.walletHistoryLoadFailed,
            textAlign: TextAlign.center,
            style: _style(12, color: _muted),
          ),
        ),
      if (body == null && _next != null)
        Center(
          child: TextButton(
            key: const ValueKey('wallet-history-more'),
            onPressed: _moreBusy ? null : _more,
            child: _moreBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_moreFailed ? l10n.retry : l10n.walletHistoryMore),
          ),
        ),
    ];
    final rows = body == null ? _items.length : 1;
    Widget item(BuildContext context, int i) {
      if (body != null) {
        return Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: 1,
          child: body,
        );
      }
      if (i >= rows) return after[i - rows];
      final row = _row(_items[i]);
      return i == 0
          ? row
          : Column(
              children: [
                const Divider(height: 1, color: _line),
                row,
              ],
            );
    }

    if (widget.ownScroll) {
      return WalletActivityList(count: rows + after.length, item: item);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WalletHistorySection.heading(l10n),
        const SizedBox(height: 6),
        for (var i = 0; i < rows + after.length; i++) item(context, i),
      ],
    );
  }
}

/// Nothing yet (owner 2027-01-02): two arrows, and what comes here.
class _NoActivity extends StatelessWidget {
  const _NoActivity({super.key});

  static final _title = moveraFont(
    fontSize: 15.5,
    height: 20 / 15.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: '${l10n.walletHistoryEmpty}. ${l10n.walletHistoryEmptyBody}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 33, bottom: 10),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              const RiderFlatIcon(RiderFlatMark.toAndFrom),
              const SizedBox(height: 13),
              Text(
                l10n.walletHistoryEmpty,
                textAlign: TextAlign.center,
                style: _title,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.walletHistoryEmptyBody,
                textAlign: TextAlign.center,
                style: RiderCalmLook.subtitle.copyWith(fontSize: 13.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

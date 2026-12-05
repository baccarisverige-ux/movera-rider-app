import 'package:movera_rider/shared/widgets/keyboard_white_underlay.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/l10n/l10n.dart';

class RideCompletedAddTip extends StatefulWidget {
  const RideCompletedAddTip({
    super.key,
    this.controller,
    this.onTipChanged,
    this.rideId,
  });

  /// The ride the tip is for: its currency and driver (rider-u166).
  final String? rideId;

  final RideCompleteController? controller;
  final ValueChanged<int?>? onTipChanged;

  @override
  State<RideCompletedAddTip> createState() => _RideCompletedAddTipState();
}

class _RideCompletedAddTipState extends State<RideCompletedAddTip> {
  late final RideCompleteController _ctl =
      widget.controller ?? AppScope.instance.rideComplete;

  /// Q5: the trip zone's tips, in its currency. The seed shows on the
  /// first frame; the zone's config replaces it once read.
  late List<Money> _amounts = _ctl.initialTips(rideId: widget.rideId);
  late final String? _driverName = _ctl.driver(rideId: widget.rideId)?.name;
  Money? _selected;

  /// v0.18.10 `tipRules`: a typed amount up to its max when allowed.
  TipRules? _rules;

  @override
  void initState() {
    super.initState();
    _loadTips();
    _loadRules();
  }

  Future<void> _loadRules() async {
    try {
      final rules = await _ctl.tipRules(rideId: widget.rideId);
      if (!mounted) return;
      setState(() => _rules = rules);
    } catch (error) {
      // Presets only.
      AppLog.warning('ride.tip_rules.not_read', extra: {'error': '$error'});
    }
  }

  Money? get _customMax {
    final rules = _rules;
    if (rules == null || !rules.customAmount) return null;
    final currency = _amounts.isEmpty ? null : _amounts.first.currency;
    final max = rules.customMax;
    if (max == null || (currency != null && max.currency != currency)) {
      return null;
    }
    return max;
  }

  /// "Other amount": whole units from 1 up to the zone's max.
  Future<void> _chooseCustom() async {
    final max = _customMax;
    if (max == null) return;
    final per = Money.minorPerMajor(max.currency);
    final field = TextEditingController();
    String? error;
    final amount = await showDialog<Money>(
      context: context,
      builder: (dialogContext) => KeyboardWhiteUnderlay(
        child: StatefulBuilder(
          builder: (dialogContext, setLocal) => AlertDialog(
            semanticLabel: context.l10n.tipCustomAmount,
            title: Text(context.l10n.tipCustomAmount),
            content: TextField(
              keyboardAppearance: MoveraKeyboard.appearance,
              autocorrect: MoveraKeyboard.autocorrect,
              enableSuggestions: MoveraKeyboard.enableSuggestions,
              textInputAction: MoveraKeyboard.action,
              key: const ValueKey('tip-custom-field'),
              controller: field,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                suffixText: currencySymbol(max.currency),
                helperText: context.l10n.tipMax(formatMoney(max)),
                errorText: error,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(context.l10n.cancel),
              ),
              TextButton(
                key: const ValueKey('tip-custom-ok'),
                onPressed: () {
                  final whole = int.tryParse(field.text.trim());
                  if (whole == null || whole < 1) {
                    setLocal(() => error = context.l10n.tipAmountNotAllowed);
                    return;
                  }
                  final money = Money(whole * per, max.currency);
                  if (money.amountMinor > max.amountMinor) {
                    setLocal(() => error = context.l10n.tipAboveMax);
                    return;
                  }
                  Navigator.of(dialogContext).pop(money);
                },
                child: Text(context.l10n.gotIt),
              ),
            ],
          ),
        ),
      ),
    );
    field.dispose();
    if (amount == null || !mounted) return;
    setState(() => _selected = amount);
    widget.onTipChanged?.call(amount.amountMinor);
  }

  Future<void> _loadTips() async {
    final List<Money> amounts;
    try {
      amounts = await _ctl.tips(rideId: widget.rideId);
    } catch (_) {
      return;
    }
    if (!mounted || _sameAmounts(amounts, _amounts)) return;
    setState(() {
      _amounts = amounts;
      if (_selected != null && !amounts.contains(_selected)) {
        _selected = null;
        widget.onTipChanged?.call(null);
      }
    });
  }

  static bool _sameAmounts(List<Money> a, List<Money> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

  void _choose(Money amount) {
    final selected = _selected == amount ? null : amount;
    setState(() => _selected = selected);
    widget.onTipChanged?.call(selected?.amountMinor);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Center(
          child: TextWidget(
            text: _driverName == null
                ? context.l10n.tipYourDriver
                : context.l10n.tipName(_driverName),
            color: AppColor.title,
            fontSize: 16,
            fontWeight: fwSemiBold,
          ),
        ),
        if (_amounts.isEmpty)
          MoveraEmptyState(
            icon: Icons.volunteer_activism_outlined,
            title: context.l10n.tipsUnavailable,
            message: context.l10n.tipsUnavailableBody,
            compact: true,
          )
        else ...[
          const SizedBox(height: 14),
          // Centre the row so chips size to their content instead of being
          // stretched full width by the completion screen's column.
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final amount in _amounts)
                  _TipChip(
                    amount: formatMoneyShort(amount),
                    selected: _selected == amount,
                    onTap: () => _choose(amount),
                  ),
                if (_customMax != null)
                  _TipChip(
                    key: const ValueKey('tip-custom'),
                    amount: _selected != null && !_amounts.contains(_selected)
                        ? formatMoneyShort(_selected!)
                        : context.l10n.tipCustomAmount,
                    label: _selected != null && !_amounts.contains(_selected)
                        ? null
                        : context.l10n.tipCustomAmountLabel,
                    selected:
                        _selected != null && !_amounts.contains(_selected),
                    onTap: _chooseCustom,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextWidget(
            text: _selected == null
                ? context.l10n.tipOptional
                : context.l10n.tipSelected(formatMoney(_selected!)),
            color: AppColor.subtitle,
            fontSize: 12,
            fontWeight: fwMedium,
          ),
          // v0.18.10 (owner G8 item 1): cash in the driver's hand, all of
          // it to the driver.
          const SizedBox(height: 4),
          TextWidget(
            key: const ValueKey('tip-cash-note'),
            text: _selected == null
                ? context.l10n.tipAllToDriver
                : context.l10n.tipCashInHand,
            color: AppColor.subtitle,
            fontSize: 12,
            fontWeight: fwMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

class _TipChip extends StatelessWidget {
  const _TipChip({
    super.key,
    required this.amount,
    required this.selected,
    required this.onTap,
    this.label,
  });

  final String amount;

  /// The screen-reader name; defaults to "Tip {amount}". Live G8 round 3: the
  /// Other amount chip read "Pourboire de Autre montant".
  final String? label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF2D5878);
    return Semantics(
      button: true,
      selected: selected,
      label: label ?? context.l10n.tipAmount(amount),
      child: Material(
        color: selected ? accent : Colors.white,
        borderRadius: BorderRadius.circular(A11y.minTap / 2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(A11y.minTap / 2),
          // No `alignment:` here — a Container given one and no width grows to
          // fill its constraints, which stretched every chip across the screen.
          // widthFactor/heightFactor keep Center shrink-wrapped to the label.
          child: Container(
            constraints: const BoxConstraints(
              minWidth: 84,
              minHeight: A11y.minTap,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(A11y.minTap / 2),
              border: Border.all(
                color: selected ? accent : AppColor.border,
                width: selected ? 2 : 1,
              ),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: TextWidget(
                text: amount,
                color: selected ? AppColor.whiteText : AppColor.title,
                fontSize: 15,
                fontWeight: fwSemiBold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

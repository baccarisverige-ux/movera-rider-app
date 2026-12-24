import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_choice_sheet.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_detail_sheet.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-3 (pictures 1n / 1c / 1d / 1j / 2c): Add Payment Method,
/// the same page from the Payment sheet and from Wallet & Payments.
/// - "Your cards" (1n) only with saved cards; a row (arrow) opens the card
///   sheet (Aa) and its remove dialog (Ab). The only way to Aa (Fable f).
/// - "Add new": Credit or debit card only (no Klarna / Revolut / Link: not in
///   the contract, Fable Q2) → the Add card pop-up (Cc) → Add card (v2).
/// - The Terms line (only on this page) and the Stripe badge at the bottom.
///
/// Answers true when a card was added or removed (the host reads its list
/// again); false otherwise.
class AddPaymentMethodPage extends StatefulWidget {
  const AddPaymentMethodPage({
    super.key,
    required this.cards,
    required this.openAddCard,
    required this.openLegal,
    this.clock,
  });

  final SavedCardsController cards;

  /// Pushes Add card (v2); true when a card was saved.
  final Future<bool> Function(BuildContext context) openAddCard;

  /// Opens the app's legal page: `terms` or `privacy`.
  final void Function(BuildContext context, String kind) openLegal;
  final DateTime Function()? clock;

  static Future<bool> open(
    BuildContext context, {
    required SavedCardsController cards,
    required Future<bool> Function(BuildContext context) openAddCard,
    required void Function(BuildContext context, String kind) openLegal,
  }) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddPaymentMethodPage(
          cards: cards,
          openAddCard: openAddCard,
          openLegal: openLegal,
        ),
      ),
    );
    return changed ?? false;
  }

  @override
  State<AddPaymentMethodPage> createState() => _AddPaymentMethodPageState();
}

class _AddPaymentMethodPageState extends State<AddPaymentMethodPage> {
  bool _changed = false;
  String? _removeError;
  late final _termsTap = TapGestureRecognizer()
    ..onTap = () => widget.openLegal(context, 'terms');
  late final _privacyTap = TapGestureRecognizer()
    ..onTap = () => widget.openLegal(context, 'privacy');

  @override
  void initState() {
    super.initState();
    widget.cards.addListener(_onCards);
    if (!widget.cards.isLoaded) widget.cards.load();
  }

  @override
  void dispose() {
    widget.cards.removeListener(_onCards);
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  void _onCards() {
    if (mounted) setState(() {});
  }

  Future<void> _addCard() async {
    final international = await AddCardChoiceSheet.show(context);
    if (!international || !mounted) return;
    final added = await widget.openAddCard(context);
    if (!added || !mounted) return;
    // Back to where Add was opened, with the list read again.
    Navigator.of(context).pop(true);
  }

  Future<void> _openCard(SavedCard card) async {
    final remove = await CardDetailSheet.show(context, card: card);
    if (!remove || !mounted) return;
    final confirmed = await RemoveCardDialog.show(context, card: card);
    if (!confirmed || !mounted) return;
    setState(() => _removeError = null);
    try {
      await widget.cards.remove(card.id);
      _changed = true;
    } catch (error) {
      AppLog.warning(
        'payments.remove_card_failed',
        extra: {
          'code': error is ApiError ? error.code : '${error.runtimeType}',
        },
      );
      if (!mounted) return;
      final l10n = context.l10n;
      setState(
        () => _removeError = error is ApiError && error.reason == 'card_in_use'
            ? l10n.cardInUseRemove
            : l10n.cardRemoveFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = (widget.clock ?? DateTime.now)();
    final cards = widget.cards.list();
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: RiderFixedTopPage(
        title: l10n.addPaymentMethodTitle,
        key: const ValueKey('add-payment-method-page'),
        backKey: const ValueKey('add-method-back'),
        backLabel: l10n.back,
        onBack: () => Navigator.of(context).maybePop(),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    top: RiderFixedTopPage.over(context) + 16,
                  ),
                  children: [
                    if (cards.isNotEmpty) ...[
                      RiderGroupHeading(l10n.yourCards, top: 0),
                      RiderRowCard(
                        children: [
                          for (final card in cards)
                            AddMethodRow(
                              key: ValueKey('your-card-${card.id}'),
                              leading: BrandMarkTile(card.brand),
                              title: card.displayName,
                              subtitle: card.expiredAt(now)
                                  ? l10n.cardExpiredUpdate
                                  : l10n.cardExpires(card.expiryLabel),
                              subtitleColor: card.expiredAt(now)
                                  ? addRed
                                  : addGrey,
                              onTap: () => _openCard(card),
                            ),
                        ],
                      ),
                      if (_removeError case final String text)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: Text(
                            text,
                            key: const ValueKey('card-remove-error'),
                            style: paymentText(13.5, color: addRed),
                          ),
                        ),
                      RiderGroupHeading(l10n.addNewHeading),
                    ],
                    RiderRowCard(
                      children: [
                        AddMethodRow(
                          key: const ValueKey('add-method-card'),
                          leading: const CardIconTile(),
                          title: l10n.creditOrDebitCard,
                          subtitle: l10n.cardBrandsShort,
                          onTap: _addCard,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _bottom(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottom(BuildContext context) {
    final l10n = context.l10n;
    final grey = paymentText(12, color: addGrey);
    final link = paymentText(
      12,
      color: addInk,
    ).copyWith(decoration: TextDecoration.underline);
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 8, 34, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            key: const ValueKey('add-method-terms'),
            TextSpan(
              style: grey,
              children: [
                TextSpan(text: l10n.addPmTermsBefore),
                TextSpan(
                  text: l10n.termsOfUse,
                  style: link,
                  recognizer: _termsTap,
                ),
                TextSpan(text: l10n.addPmTermsAnd),
                TextSpan(
                  text: l10n.privacyPolicy,
                  style: link,
                  recognizer: _privacyTap,
                ),
                TextSpan(text: l10n.addPmTermsEnd),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          const PoweredByStripeBadge(),
        ],
      ),
    );
  }
}

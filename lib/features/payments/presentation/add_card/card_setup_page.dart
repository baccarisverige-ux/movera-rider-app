import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/add_card_controller.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_input_slot.dart';
import 'package:movera_rider/features/payments/presentation/add_card/never_cut_column.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-3 (owner option C, picture D1-final-add-card-v2): the
/// full-screen Add card page. Card information (Stripe's own field), the
/// 0 kr box, the consent text the server stores (Fable Q1), the black Add
/// card button with the lock, the PCI line and the Stripe badge. No scan
/// card, no Link button, no "Save my info" box.
///
/// With the keyboard open the page scrolls (the form first, the PCI line and
/// the badge after it: they may be covered, they never jump over the form).
/// Answers the saved card, or null.
class CardSetupPage extends StatefulWidget {
  const CardSetupPage({
    super.key,
    required this.controller,
    this.cardInput = stripeCardInput,
  });

  final AddCardController controller;

  /// Stripe's field in the app; a stand-in in tests (a native view does
  /// not draw there).
  final CardInputBuilder cardInput;

  static Future<SavedCard?> open(
    BuildContext context, {
    required AddCardController controller,
    CardInputBuilder cardInput = stripeCardInput,
  }) {
    return Navigator.of(context).push<SavedCard>(
      MaterialPageRoute<SavedCard>(
        builder: (_) =>
            CardSetupPage(controller: controller, cardInput: cardInput),
      ),
    );
  }

  @override
  State<CardSetupPage> createState() => _CardSetupPageState();
}

class _CardSetupPageState extends State<CardSetupPage> {
  AddCardController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _c.start();
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    // Leaving drops a checked card that was not saved (Fable D-3 rule a).
    _c.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    final card = await _c.submit();
    if (card != null && mounted) Navigator.of(context).pop(card);
  }

  String? _errorText(BuildContext context) {
    final l10n = context.l10n;
    return switch (_c.reason) {
      'card_attempts_blocked' => l10n.cardAttemptsBlocked,
      'card_setup_rate_limited' => l10n.cardSetupRateLimited,
      'card_limit_reached' => l10n.cardLimitReached,
      'card_not_found' => l10n.cardNotAdded,
      'card_declined' => l10n.cardCheckDeclined,
      'could_not_start' => l10n.cardCheckCouldNotStart,
      'not_available' => l10n.cardAddNotAvailable,
      'network' => l10n.cardAddNoConnection,
      'save_failed' => l10n.cardSavePending,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _errorText(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      key: const ValueKey('add-card-page'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          NeverCutColumn(
                            gap: _gapUnderField(keyboard),
                            // Keyboard open: the button is pinned under the
                            // visible part.
                            fold: keyboard ? box.maxHeight : null,
                            first: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AddPageHeader(
                                  title: l10n.addCard,
                                  backKey: 'add-card-back',
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    28,
                                    20,
                                    10,
                                  ),
                                  child: Text(
                                    l10n.cardInformation,
                                    style: paymentText(16, color: addGrey),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  child: KeyedSubtree(
                                    key: const ValueKey('add-card-field'),
                                    child: widget.cardInput(
                                      context,
                                      (complete) =>
                                          _c.cardChanged(complete: complete),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            second: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 20),
                              child: NoMoneyTakenBox(
                                key: ValueKey('add-card-zero'),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(height: keyboard ? 8 : 16),
                                Text(
                                  // Shown = stored: the server's own text (Q1).
                                  _c.consentText ?? l10n.cardConsentFallback,
                                  key: const ValueKey('add-card-consent'),
                                  style: paymentText(14.5, color: addGrey),
                                ),
                                const SizedBox(height: 16),
                                if (!keyboard) _button(context),
                                if (error != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Text(
                                      error,
                                      key: const ValueKey('add-card-error'),
                                      style: paymentText(14, color: addRed),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          // Keyboard open: the note and the badge are not
                          // drawn (never half a sentence behind the button,
                          // Fable D-3 FIX 2); they come back when it closes.
                          if (!keyboard)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                28,
                                24,
                                28,
                                16,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    l10n.cardStoredByStripe,
                                    key: const ValueKey('add-card-pci'),
                                    textAlign: TextAlign.center,
                                    style: paymentText(14, color: addGrey),
                                  ),
                                  const SizedBox(height: 14),
                                  const PoweredByStripeBadge(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Keyboard open: the button sits right above it (picture Ci);
            // the form scrolls above it.
            if (keyboard)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                child: _button(context),
              ),
          ],
        ),
      ),
    );
  }

  /// 20 under the card's rows; closer with the keyboard open. On iPhone most
  /// of it is Stripe's own line for an error text.
  static double _gapUnderField(bool keyboard) =>
      defaultTargetPlatform == TargetPlatform.iOS
      ? 20 - cardInputErrorLine
      : (keyboard ? 8 : 20);

  Widget _button(BuildContext context) {
    final l10n = context.l10n;
    final enabled = _c.canSubmit;
    final busy = _c.busy && _c.stage != AddCardStage.starting;
    return SizedBox(
      height: 54,
      child: FilledButton(
        key: const ValueKey('add-card-submit'),
        onPressed: enabled ? _submit : null,
        style: FilledButton.styleFrom(
          backgroundColor: addInk,
          disabledBackgroundColor: addInk.withValues(alpha: 0.35),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              )
            else
              Text(
                _c.isTryAgain ? l10n.tryAgain : l10n.addCard,
                style: paymentText(
                  17,
                  weight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            const Align(
              alignment: Alignment.centerRight,
              child: Icon(Icons.lock_rounded, size: 18, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// Where the Add card page is.
enum AddCardStage {
  /// `POST /rider/cards/setup-intent` is on its way.
  starting,

  /// The form can be filled; Add card works once the card is complete.
  ready,

  /// Stripe checks the card (the bank check included).
  checking,

  /// The checked card is sent to the server.
  saving,

  /// Stripe checked the card but the server did not answer: the card is
  /// kept here and "Try again" sends only the save again.
  saveFailed,

  /// Nothing more to do on this page (the reason says why).
  failed,

  /// The card is saved and the list read again.
  added,
}

/// Payment screens D-3 (Add card v2, owner option C): the 0 kr card check.
/// Setup-intent → Stripe's own confirm (the card number stays in Stripe's
/// field) → `POST /rider/cards` with the `pm_…` id → the saved cards read
/// again. Never a retry loop; never a second setup-intent or a second Stripe
/// call for one card (Fable D-3 rules a / b / c).
///
/// [reason] is a code the page maps to its text: `card_attempts_blocked`,
/// `card_setup_rate_limited`, `card_limit_reached`, `card_not_found`,
/// `card_declined`, `could_not_start`, `not_available`, `network`,
/// `save_failed`.
class AddCardController extends ChangeNotifier {
  AddCardController({
    required CardSetupRepository setup,
    required CardSetupConfirm confirm,
    required Future<void> Function() refreshCards,
  }) : _setup = setup,
       _confirm = confirm,
       _refreshCards = refreshCards;

  final CardSetupRepository _setup;
  final CardSetupConfirm _confirm;
  final Future<void> Function() _refreshCards;

  AddCardStage _stage = AddCardStage.starting;
  CardSetup? _intent;
  bool _complete = false;
  String? _reason;
  String? _checkedCard;
  SavedCard? _added;
  bool _disposed = false;

  AddCardStage get stage => _stage;
  String? get reason => _reason;
  SavedCard? get added => _added;

  /// The consent text the server stores with the card; null until the
  /// setup answers or when it sent none (the page shows the contract text).
  String? get consentText => _intent?.consentText;

  /// Stripe's field says the card is complete (number, expiry, CVC). Only
  /// this flag is read from the field.
  bool get complete => _complete;

  /// The button works: a complete card on a ready form, or "Try again"
  /// after a failed save. Never while starting / checking / saving.
  bool get canSubmit =>
      (_stage == AddCardStage.ready && _complete) ||
      _stage == AddCardStage.saveFailed;

  /// The button reads "Try again" (only the save is sent again).
  bool get isTryAgain => _stage == AddCardStage.saveFailed;

  bool get busy =>
      _stage == AddCardStage.starting ||
      _stage == AddCardStage.checking ||
      _stage == AddCardStage.saving;

  void _set(AddCardStage stage, {String? reason}) {
    if (_disposed) return;
    _stage = stage;
    _reason = reason;
    notifyListeners();
  }

  Future<void> start() async {
    try {
      final intent = await _setup.start();
      if (_disposed) return;
      _intent = intent;
      _set(AddCardStage.ready);
    } catch (error) {
      _set(AddCardStage.failed, reason: _reasonOf(error, starting: true));
    }
  }

  void cardChanged({required bool complete}) {
    if (_disposed || complete == _complete) return;
    _complete = complete;
    notifyListeners();
  }

  /// "Add card" (or "Try again"). Two fast taps make one check: the stage
  /// leaves `ready` before anything is awaited.
  Future<SavedCard?> submit() async {
    if (!canSubmit) return null;
    final checked = _checkedCard;
    if (_stage == AddCardStage.saveFailed && checked != null) {
      return _save(checked);
    }
    _set(AddCardStage.checking);
    var intent = _intent;
    if (intent == null) {
      // Fable D-3 FIX 1: after a decline every new try starts with a NEW
      // setup-intent, so the server's limiter (429 card_attempts_blocked)
      // sees it; a refusal there means no Stripe call at all.
      try {
        intent = _intent = await _setup.start();
      } catch (error) {
        final reason = _reasonOf(error, starting: true);
        final blocked =
            reason == 'card_attempts_blocked' ||
            reason == 'card_setup_rate_limited';
        _set(
          blocked ? AddCardStage.failed : AddCardStage.ready,
          reason: reason,
        );
        return null;
      }
      if (_disposed) return null;
    }
    final result = await _confirm(intent.clientSecret, intent.publishableKey);
    // Left the page meanwhile: the card is dropped, nothing is saved and
    // nothing is shown (Fable D-3 rule c).
    if (_disposed) return null;
    switch (result) {
      case CardSetupAdded(:final paymentMethodId):
        _checkedCard = paymentMethodId;
        return _save(paymentMethodId);
      case CardSetupCancelled():
        _set(AddCardStage.ready);
      case CardSetupFailed():
        // The bank refused: this SetupIntent is not tried again.
        _intent = null;
        _set(AddCardStage.ready, reason: 'card_declined');
      case CardSetupCouldNotStart():
        _set(AddCardStage.ready, reason: 'could_not_start');
    }
    return null;
  }

  Future<SavedCard?> _save(String paymentMethodId) async {
    _set(AddCardStage.saving);
    final SavedCard card;
    try {
      card = await _setup.save(
        paymentMethodId,
        setupIntentId: _intent?.setupIntentId,
      );
    } catch (error) {
      if (_disposed) return null;
      final reason = _reasonOf(error, starting: false);
      // Only a lost answer can be sent again; a refusal stays a refusal.
      _set(
        reason == 'network' || reason == 'save_failed'
            ? AddCardStage.saveFailed
            : AddCardStage.failed,
        reason: reason == 'network' ? 'save_failed' : reason,
      );
      return null;
    }
    _checkedCard = null;
    try {
      await _refreshCards();
    } catch (error) {
      AppLog.warning(
        'payments.add_card_refresh_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
    _added = card;
    _set(AddCardStage.added);
    return card;
  }

  static String _reasonOf(Object error, {required bool starting}) {
    AppLog.warning(
      starting ? 'payments.add_card_start_failed' : 'payments.add_card_failed',
      extra: {
        'code': error is ApiError ? error.code : error.runtimeType.toString(),
        if (error is ApiError && error.reason != null) 'reason': error.reason,
      },
    );
    if (error is! ApiError) return starting ? 'network' : 'save_failed';
    switch (error.reason) {
      case 'card_attempts_blocked':
      case 'card_setup_rate_limited':
      case 'card_limit_reached':
      case 'card_not_found':
        return error.reason!;
    }
    final status = error.statusCode;
    if (status == null || status >= 500 || status == 408) {
      return starting ? 'network' : 'save_failed';
    }
    if (status == 429) return 'card_setup_rate_limited';
    return starting ? 'not_available' : 'card_not_found';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

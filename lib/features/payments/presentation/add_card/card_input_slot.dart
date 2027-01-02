import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Builds the card field of Add card. [onComplete] gets only whether the
/// card is complete; nothing else of the card ever leaves the field.
typedef CardInputBuilder =
    Widget Function(BuildContext context, ValueChanged<bool> onComplete);

/// The room Stripe keeps under its iPhone rows for an error text.
const double cardInputErrorLine = 18;

/// The edge round Stripe's form.
const Color cardInputEdge = Color(0xFFE3E3E5);

/// The height Stripe's own form takes on [platform] (its defaults; the
/// test stand-in uses the same frame).
double cardInputHeight(TargetPlatform platform) =>
    platform == TargetPlatform.iOS
    ? kCardFormFieldDefaultIOSHeight
    : kCardFormFieldDefaultAndroidHeight;

/// Stripe's iPhone form, which our copy measures. Not Safari on an iPhone,
/// which counts as iOS too.
bool _iPhoneForm(bool web) =>
    !web && defaultTargetPlatform == TargetPlatform.iOS;

/// 20 under the card's rows; closer with the keyboard open. On iPhone most
/// of it is Stripe's own line for an error text.
double gapUnderCardInput(bool keyboard, {bool web = kIsWeb}) =>
    _iPhoneForm(web) ? 20 - cardInputErrorLine : (keyboard ? 8 : 20);

/// Payment screens D-3: Stripe's own native card form (number, MM/YY, CVC;
/// Stripe draws the brand icons). The number is typed into Stripe's view and
/// read only by Stripe's confirmSetupIntent; this app reads only
/// `details.complete` (dangerouslyGetFullCardDetails stays false, the
/// package default). No postal code (picture v2, job 15): on Android by
/// [CardFormField.enablePostalCode]; on iOS that setting does nothing, there
/// our copy packages/stripe_ios asks for it only for US, GB and CA.
Widget stripeCardInput(
  BuildContext context,
  ValueChanged<bool> onComplete, {
  bool web = kIsWeb,
}) {
  final field = CardFormField(
    key: const ValueKey('stripe-card-field'),
    enablePostalCode: false,
    style: CardFormStyle(
      backgroundColor: Colors.white,
      // As light as the lines between its rows (owner 2027-01-02).
      borderColor: cardInputEdge,
      borderWidth: 1,
      borderRadius: 6,
      textColor: RiderLook.ink,
      placeholderColor: const Color(0xFF8A909B),
      fontSize: 17,
    ),
    onCardChanged: (details) => onComplete(details?.complete ?? false),
  );
  return _iPhoneForm(web) ? CardFormHeight(child: field) : field;
}

/// Job 15 (owner 2026-12-22: nothing empty where the postal code was): on
/// iPhone Stripe's form is as tall as it says it needs (our copy
/// packages/stripe_ios measures it: three rows, four with a postal code,
/// more with large text; always with its own line for an error under the
/// rows). [cardInputHeight] until the first measure, and when none comes.
class CardFormHeight extends StatefulWidget {
  const CardFormHeight({super.key, required this.child});

  final Widget child;

  static const channel = MethodChannel('movera/card_form_height');

  @override
  State<CardFormHeight> createState() => _CardFormHeightState();
}

class _CardFormHeightState extends State<CardFormHeight> {
  /// The newest field listens: leaving an older one must not silence it.
  static _CardFormHeightState? _listening;

  double _height = cardInputHeight(TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _listening = this;
    CardFormHeight.channel.setMethodCallHandler(_onCall);
  }

  @override
  void dispose() {
    if (_listening == this) {
      _listening = null;
      CardFormHeight.channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  Future<void> _onCall(MethodCall call) async {
    final height = call.arguments;
    if (call.method != 'height' || height is! double || !mounted) return;
    // Not a card form's height (also NaN): keep what is shown.
    if (!(height >= 100 && height <= 600) || height == _height) return;
    setState(() => _height = height);
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: _height, child: widget.child);
}

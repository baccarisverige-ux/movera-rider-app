import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';

/// One tap on a ride's Payment row = one Payment page. Each ride screen
/// (searching, driver on the way and in trip, a booked ride) holds one and
/// opens the page only through [run].
///
/// The value is true from the tap until the page opens (the row shows its
/// ring); a tap while the page is on its way or open does nothing. Released
/// when the page closes, on an error, when nothing opens (the ride ended)
/// and as soon as the tapped place is gone (the sheet was closed), so the
/// next sheet starts free. It holds nothing that must be disposed.
class RidePaymentOpening extends ChangeNotifier
    implements ValueListenable<bool> {
  /// Where the running tap came from; null when none is running.
  BuildContext? _from;
  bool _reading = false;

  bool get _running => _from?.mounted ?? false;

  @override
  bool get value => _reading && _running;

  /// Loads the switch ([load], a deferred library), then calls [open] with
  /// the call to make when the page opens. [context]: the tapped place.
  Future<void> run(
    BuildContext context, {
    required Future<void> Function() load,
    required Future<void> Function(VoidCallback opened) open,
  }) async {
    if (_running) return;
    _from = context;
    _set(true);
    // A later run (another sheet) is never ended by this one.
    void ifMine(VoidCallback act) {
      if (identical(_from, context)) act();
    }

    try {
      if (!await loadPaySwitch(context, load) || !context.mounted) return;
      await open(() => ifMine(() => _set(false)));
    } finally {
      ifMine(() {
        _from = null;
        _set(false);
      });
    }
  }

  void _set(bool reading) {
    _reading = reading;
    notifyListeners();
  }
}

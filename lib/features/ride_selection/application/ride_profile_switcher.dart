import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// Owner 2026-12-25: "when I click on business, I don't want to open all the
/// screen". On Choose a ride a touch on the Personal / Business button
/// switches at once, and the ride's payment method changes with it, in the
/// same moment: the profile and the method shown are always the ones an
/// order carries.
///
/// The other profile's method is read when the screen opens, so a touch does
/// not wait. When it is not known yet, nothing changes until it is
/// ([waiting]); a second touch takes the first one back.
class RideProfileSwitcher extends ChangeNotifier {
  RideProfileSwitcher({
    required Future<bool> Function() loadBusiness,
    required Future<void> Function(bool business) saveBusiness,
    required Future<String?> Function(bool business) methodOf,
    required String? Function() chosenMethod,
    required void Function(String? method) useMethod,
    required bool Function() maySwitch,
  }) : _loadBusiness = loadBusiness,
       _saveBusiness = saveBusiness,
       _methodOf = debugMethodOf ?? methodOf,
       _chosenMethod = chosenMethod,
       _useMethod = useMethod,
       _maySwitch = maySwitch;

  /// Tests answer the profiles' default methods.
  @visibleForTesting
  static Future<String?> Function(bool business)? debugMethodOf;

  final Future<bool> Function() _loadBusiness;
  final Future<void> Function(bool business) _saveBusiness;

  /// A profile's default method (its brand); null: not known.
  final Future<String?> Function(bool business) _methodOf;

  /// The ride's method now; null while its default is still being read.
  final String? Function() _chosenMethod;

  /// Takes a method for the ride; null or one the ride does not offer: the
  /// ride keeps its own.
  final void Function(String? method) _useMethod;

  /// False while an order is being sent.
  final bool Function() _maySwitch;

  bool _business = false;
  bool get business => _business;

  /// How often the rider switched: the button moves only then, not when the
  /// screen reads the profile.
  int _turns = 0;
  int get turns => _turns;

  bool _waiting = false;
  bool get waiting => _waiting;

  /// The method each profile gets when it is switched to: its default, or
  /// the one it had on this ride before.
  final Map<bool, String?> _methods = {};
  int _reads = 0;
  int _touches = 0;
  bool _disposed = false;

  /// Reads the profile, and the other one's method for a later touch. Also
  /// after the Payment page: everything may have changed there.
  Future<void> read() async {
    cancelWaiting();
    _methods.clear();
    final read = ++_reads;
    final touches = _touches;
    final business = await _loadBusiness();
    if (_disposed || read != _reads || touches != _touches) return;
    if (business != _business) {
      _business = business;
      notifyListeners();
    }
    unawaited(_learn(!business));
  }

  Future<String?> _learn(bool business) async {
    final read = _reads;
    String? method;
    try {
      method = await _methodOf(business);
    } catch (error) {
      AppLog.warning(
        'select_ride.profile_method_failed',
        extra: {'error': '$error'},
      );
      return null;
    }
    if (read == _reads && method != null) {
      _methods.putIfAbsent(business, () => method);
    }
    return method;
  }

  /// A touch on the button; the last one counts.
  Future<void> touch() async {
    if (_disposed || !_maySwitch()) return;
    if (_waiting) return cancelWaiting();
    final touch = ++_touches;
    final to = !_business;
    var method = _methods[to];
    if (method == null) {
      _waiting = true;
      notifyListeners();
      method = await _learn(to);
      if (_disposed || touch != _touches || !_waiting) return;
      _waiting = false;
      if (!_maySwitch()) return notifyListeners();
    }
    final left = _chosenMethod();
    if (left != null) _methods[_business] = left;
    _business = to;
    _turns++;
    unawaited(
      _saveBusiness(to).catchError((Object _) {
        // Said in the log there; this run of the app keeps the choice.
      }),
    );
    _useMethod(method);
    notifyListeners();
    if (left == null) unawaited(_learn(!to));
  }

  /// The order goes with what is shown: a switch still waiting is dropped.
  void cancelWaiting() {
    if (!_waiting) return;
    _touches++;
    _waiting = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

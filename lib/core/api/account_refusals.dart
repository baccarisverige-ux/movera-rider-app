import 'package:movera_rider/core/api/api_error.dart';

/// Contract 0.18.231 `supportDesk.releaseConditions`: a call answered 403
/// `account_suspended` leads to the blocked screen once, with no loop of
/// calls. While the rider is blocked, a read the server refused is not sent
/// again by a timer; the caller gets the same refusal from here.
class AccountRefusals {
  /// Shows the blocked screen (wired by the app, see `AppScope`).
  static void Function(ApiError refusal)? onRefused;

  /// Whether the app still knows the rider as blocked.
  static bool Function() blocked = () => false;

  /// Safety: a read of the ride is held only this long, so a ride that is
  /// going is never left without news by one refusal.
  static const rideHold = Duration(seconds: 30);

  static DateTime Function() now = DateTime.now;

  final Map<String, ({ApiError refusal, DateTime at})> _held = {};

  static String _bare(String path) => path.split('?').first;

  /// Also the two reads that end the block or bring a ride back.
  static bool _shortly(String path) =>
      path.startsWith('/api/v1/trips/') ||
      path.startsWith('/api/v1/rides/') ||
      path == '/api/v1/rider/trips/active' ||
      path == '/api/v1/rider/profile';

  /// The refusal this read already got, or null when it may be sent.
  ApiError? heldFor(String path) {
    if (_held.isEmpty) return null;
    if (!blocked()) {
      _held.clear();
      return null;
    }
    final bare = _bare(path);
    final held = _held[bare];
    if (held == null) return null;
    if (_shortly(bare) && now().difference(held.at) >= rideHold) {
      _held.remove(bare);
      return null;
    }
    return held.refusal;
  }

  /// The server refused [path]; only a read ([hold]) is held.
  void refused(String path, ApiError refusal, {required bool hold}) {
    onRefused?.call(refusal);
    if (hold) {
      _held[_bare(path)] = (refusal: refusal, at: now());
    }
  }

  /// The rider is back in the app: every read may be sent once more.
  void clear() => _held.clear();
}

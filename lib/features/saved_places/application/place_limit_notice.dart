import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';

/// LIVE-23: the server refused a saved place over the country's number
/// (409 `too_many_places`). Said on whatever page the rider is.
void showPlaceLimitNotice() {
  final context = moveraNavigatorKey.currentContext;
  if (context == null) return;
  MoveraToast.show(
    context,
    context.l10n.savedPlacesLimit,
    duration: const Duration(seconds: 6),
  );
}

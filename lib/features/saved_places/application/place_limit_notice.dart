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

/// R11.1: the server refused a saved place's change for good, so its own
/// value shows again. [removed] is the place's name when it was a removal.
void showPlaceRefusedNotice({String? removed}) {
  final context = moveraNavigatorKey.currentContext;
  if (context == null) return;
  final words = context.l10n;
  MoveraToast.show(
    context,
    removed == null ? words.spSaveFailed : words.spRemoveFailed(removed),
    duration: const Duration(seconds: 6),
  );
}

import 'dart:async';

import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/core/web/web_maps_available.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner job "Fast start behind the intro" (REMINDERS 144/145): the start
/// order. [early] is started first and never awaited, so the position
/// search and the map load run while [boot] (the boot steps behind the
/// intro) runs; [firstScreen] (runApp) comes after [boot] only. The intro
/// is as long as before: nothing here waits for [early].
///
/// L-RIDER-SAFARI-START (CI run 51528153593, WebKit): [firstScreen] comes
/// also when a boot step throws. Before, one such error left the page empty
/// for good (no runApp). The error is not caught here: it still goes on to
/// the crash reports and to the browser's page error check.
///
/// Owner 08:52: [early] is inside the net too: when it throws, the boot
/// steps and the first screen still come, and its error goes on after them
/// (the first error, once).
Future<void> runAppStart({
  required void Function() early,
  required Future<void> Function() boot,
  required void Function() firstScreen,
}) async {
  (Object, StackTrace)? failure;
  try {
    early();
  } catch (error, stack) {
    failure = (error, stack);
  }
  try {
    await boot();
  } catch (error, stack) {
    failure ??= (error, stack);
  } finally {
    firstScreen();
  }
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
}

/// What starts with the intro: for a rider who will see Home (signed in,
/// or a build whose Home needs no sign-in), the map script (web; LT-4 keeps
/// it off the sign-in screen) and, when location is already allowed, the
/// one position request Home reuses. Never asks for anything.
void startBehindIntro() {
  unawaited(
    StartWarmup.start(
      location: AppScope.instance.location,
      signedIn: () async {
        final home = await homeComesFirst();
        unawaited(rememberHomeFirst(home));
        return home;
      },
      warmMap: requestGoogleMaps,
    ),
  );
}

/// As the start route decides: Home without sign-in (demo), else a stored
/// session (access and refresh token).
Future<bool> homeComesFirst() async {
  const env = AppEnv.current;
  if (!env.authRequired && !env.authPreview) return true;
  final tokens = AppScope.instance.tokens;
  return (await tokens.readAccess())?.isNotEmpty == true &&
      (await tokens.readRefresh())?.isNotEmpty == true;
}

/// The flag web/index.html reads at the next page start to load Maps
/// JavaScript with the page (stored by SharedPreferences web as
/// `flutter.movera.web.home_first` in localStorage).
const homeFirstKey = 'movera.web.home_first';

/// Remembers whether this start opened Home (true) or the sign-in screen
/// (removed). Best effort.
Future<void> rememberHomeFirst(bool home) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (home) {
      await prefs.setBool(homeFirstKey, true);
    } else {
      await prefs.remove(homeFirstKey);
    }
  } catch (_) {
    // Only a speed hint.
  }
}

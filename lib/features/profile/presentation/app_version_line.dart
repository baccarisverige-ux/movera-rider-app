import 'package:movera_rider/core/observability/crash_report.dart';

/// The app version and build number, read from the build
/// (`--dart-define=MOVERA_APP_VERSION=<version>+<build>`, as the crash
/// reports use it). It stands only at the foot of the menu (owner
/// 2026-12-26; before also on the Account screen).
abstract final class AppVersionLine {
  /// "1.0.0 (583)", "1.0.0" or, on a local build, "dev".
  static String short(String raw) {
    final parts = CrashReport.splitVersion(raw);
    final build = parts.build;
    return build == null ? parts.version : '${parts.version} ($build)';
  }
}

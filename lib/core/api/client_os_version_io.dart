import 'dart:io' show Platform;

/// iOS: `Platform.operatingSystemVersion` is e.g. "Version 26.1 (Build
/// 23B85)". Android: it is the Linux kernel string, not the Android release,
/// so nothing is sent (reading the release needs a native plugin; Fable
/// 2026-12-05: none added).
String? clientOsVersion() =>
    Platform.isIOS ? Platform.operatingSystemVersion : null;

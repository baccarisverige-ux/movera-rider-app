/// Which saved settings are about a rider (L-RIDER-SESSION-GUARD-OPEN).
abstract final class RiderKeys {
  /// The last GPS position (`LocationRepository`), the one rider key without
  /// the `movera_` start.
  static const lastGoodFix = 'movera.location.last_good_fix.v1';

  /// `movera_` keys that say nothing about a rider: the device's own marks
  /// and the public answers kept per zone or country. The emergency numbers
  /// are among them, so 112 and its neighbours stay readable.
  static const _notAboutARider = <String>[
    'movera_onboarding_done',
    'movera_ride_catalog_v1',
    'movera_app_language',
    'movera_install_seen',
    'movera_session_signed_out',
    'movera_rider_zones_v1',
    'movera_rider_emergency_numbers_v1',
    'movera_rider_config_v1_',
    'movera_rider_content_v1_',
    'movera_rider_legal_v1_',
  ];

  static bool isRiders(String key) =>
      key == lastGoodFix ||
      key.startsWith('movera_') && !_notAboutARider.any(key.startsWith);
}

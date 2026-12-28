import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/ride_pin.dart';
import 'package:movera_rider/features/safety/domain/safety_preferences.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/features/safety/presentation/how_movera_protects_page.dart';
import 'package:movera_rider/features/safety/presentation/pin_verification_page.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_page.dart';
import 'package:movera_rider/features/safety/presentation/safety_tips_page.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';

SafetyController safety() => SafetyController(
  session: SafetyStore(
    local: PreferencesSafetyLocalDataSource(memoryOnly: true),
  ),
);

const driver = MatchedDriver(
  id: 'd1',
  firstName: 'Anders',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'V60',
  vehicleColor: 'White',
  plate: 'ABC 123',
);

/// A rider who has set things up: two contacts, sharing on, a PIN. [live]:
/// as on movera-server, where the PIN page has the rider's own switch.
class _FilledStore extends SafetyStore {
  _FilledStore({required this.live})
    : super(local: PreferencesSafetyLocalDataSource(memoryOnly: true));

  final bool live;

  @override
  bool get served => !live;
  @override
  bool get pinAlways => true;
  @override
  Future<void> refreshPinAlways() async {}
  @override
  RidePin get pin => const RidePin(pinId: 'p', userId: 'u', pin: '4821');
  @override
  SafetyPreferences get preferences => const SafetyPreferences(
    pinRequired: true,
    tripShareEnabled: true,
    tripShareMode: TripShareMode.auto,
  );
  @override
  List<EmergencyContact> get contacts => const [
    EmergencyContact(
      id: 'c1',
      userId: 'u',
      name: 'Anna',
      phoneE164: '+46700000001',
      relationship: 'Partner',
      isPrimary: true,
      shareTrips: true,
    ),
    EmergencyContact(
      id: 'c2',
      userId: 'u',
      name: 'Bo',
      phoneE164: '+46700000002',
      relationship: 'Friend',
    ),
  ];
}

SafetyController filled({bool live = false}) {
  ServerFeatures.apply({'pin': true});
  return SafetyController(session: _FilledStore(live: live))..hasLoaded = true;
}

/// The same pages with something on them; the drawings do not show these.
final filledPages = <String, Widget Function()>{
  'pin_code': () => PinVerificationPage(controller: filled()),
  'pin_live': () => PinVerificationPage(controller: filled(live: true)),
  'contacts_list': () => EmergencyContactsPage(controller: filled()),
  'contact_editor': () => EmergencyContactsPage(controller: filled()),
  'share_list': () => TripSharePage(controller: filled()),
};

/// The six pages that are blue at the top.
final safetyPages = <String, Widget Function()>{
  'pin': () => PinVerificationPage(controller: safety()),
  'contacts': () => EmergencyContactsPage(controller: safety()),
  'share': () => TripSharePage(controller: safety()),
  'trip_check': () => RideCheckPage(controller: safety()),
  'tips': () => const SafetyTipsPage(),
  'protects': () => const HowMoveraProtectsPage(),
};

/// The driver sheet as the app opens it, over a grey map.
class ArrivedOverMap extends StatefulWidget {
  const ArrivedOverMap({super.key});

  @override
  State<ArrivedOverMap> createState() => _ArrivedOverMapState();
}

class _ArrivedOverMapState extends State<ArrivedOverMap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showDriverArrivedSheet(context, driver: driver, pin: '4821');
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: Color(0xFFB9B4BC));
}

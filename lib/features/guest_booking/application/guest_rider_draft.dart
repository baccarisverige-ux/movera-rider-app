import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/guest_booking/domain/guest_name.dart';

/// Guest booking R2 (contract v0.18.205): the "For me" pill shows only when
/// the zone's `features.guestBooking` is on; absent = off.
bool guestBookingOn(RiderAppConfig? config) =>
    config?.feature('guestBooking') ?? false;

/// Guest booking R7: who rides in the booking being made now. Memory only:
/// never written to the phone, forgotten once the ride is booked or the
/// rider starts a new booking, never copied by "Book again".
class GuestRiderDraft extends ChangeNotifier {
  GuestRiderDraft._();

  static final GuestRiderDraft instance = GuestRiderDraft._();

  String? _name;

  /// The guest's normalised name, or null when the rider rides (Me).
  String? get name => _name;

  /// The last guest added in this booking, kept in "Who is riding?" while
  /// the rider switches back to Me (mockup v8 step 5).
  String? _offered;
  String? get offered => _offered ?? _name;

  /// Picks [value] as the rider for this booking; null (or an invalid
  /// name) = Me.
  void choose(String? value) {
    final next = GuestName.normalise(value);
    if (next != null) _offered = next;
    if (next == _name) return;
    _name = next;
    notifyListeners();
  }

  /// Fable G1 (b): the zone's `features.guestBooking` as last read (Home
  /// reads it each time Plan your ride opens); off until read. Off = no
  /// guestName is sent, whatever the draft holds.
  bool featureOn = false;

  /// The name for the POST /trips body: the guest only while the zone's
  /// switch is on at send time; else null (the holder rides).
  String? get nameToSend => featureOn ? _name : null;

  /// Fable G1 (a): one booking flow from Home (Plan your ride, now or
  /// later, and Choose your ride). A new booking starts as Me, and leaving
  /// the flow back to Home (abandoned, or failed and dropped) forgets the
  /// guest. A booked ride has already read its name by then.
  Future<T> bookingFlow<T>(Future<T> Function() flow) async {
    clear();
    try {
      return await flow();
    } finally {
      clear();
    }
  }

  /// Back to Me and nothing remembered.
  void clear() {
    final had = _name != null || _offered != null;
    _name = null;
    _offered = null;
    if (had) notifyListeners();
  }

  @override
  String toString() => 'GuestRiderDraft(${_name == null ? 'me' : 'guest'})';
}

/// Guest booking R6: the guest name of each trip this run of the app has
/// seen (booked here, or read back from the server). Memory only.
class GuestNames extends ChangeNotifier {
  GuestNames._();

  static final GuestNames instance = GuestNames._();

  final Map<String, String> _byTrip = {};

  String? of(String? tripId) => tripId == null ? null : _byTrip[tripId];

  void remember(String? tripId, String? guestName) {
    if (tripId == null || tripId.isEmpty) return;
    final name = GuestName.normalise(guestName);
    if (name == null || _byTrip[tripId] == name) return;
    _byTrip[tripId] = name;
    notifyListeners();
  }

  /// Reads `guestName` of a contract trip (TripProjection, Receipt, a
  /// history item): its id is `tripId`, else `id`.
  void readTrip(Object? json) {
    if (json is! Map) return;
    final id = json['tripId'] ?? json['id'] ?? json['rideId'];
    if (id is! String) return;
    final name = json['guestName'];
    if (name is String) remember(id, name);
  }

  /// Signed out: forget every name.
  void clearAll() {
    if (_byTrip.isEmpty) return;
    _byTrip.clear();
    notifyListeners();
  }

  @visibleForTesting
  void clearForTest() => _byTrip.clear();

  @override
  String toString() => 'GuestNames(${_byTrip.length})';
}

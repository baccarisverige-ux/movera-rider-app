import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/domain/support.dart';

import '../plan_proofs/job19_support_server.dart';

/// Rides and tickets for the support screens (example names only).
Reservation supportTrip(
  String id, {
  String to = 'Odenplan 2, 113 22 Stockholm',
  String from = 'Sergels torg 1, 111 57 Stockholm',
  DateTime? at,
  double price = 259,
  String type = 'Movera',
  bool cancelled = false,
  String payment = 'Apple Pay',
}) => Reservation(
  reservationId: 'ondemand-$id',
  createdAt: at ?? DateTime(2026, 12, 21, 21, 30),
  scheduledPickupAt: at ?? DateTime(2026, 12, 21, 21, 38),
  pickup: ReservationPlace(label: from),
  destination: ReservationPlace(label: to),
  categoryId: 'economy',
  categoryName: type,
  categoryImage: '',
  price: price,
  paymentMethod: payment,
  status: cancelled ? ReservationStatus.cancelled : ReservationStatus.completed,
);

SupportRide supportRide(
  String id, {
  String to = 'Odenplan 2, 113 22 Stockholm',
  DateTime? at,
  double price = 259,
  bool cancelled = false,
}) => SupportController.rideFor(
  supportTrip(id, to: to, at: at, price: price, cancelled: cancelled),
);

/// The rides of the approved picture.
List<SupportRide> pictureRides() => [
  supportRide('trp_1'),
  supportRide(
    'trp_2',
    to: 'Sergels torg 1, 111 57 Stockholm',
    at: DateTime(2026, 12, 20, 17, 45),
    price: 0,
    cancelled: true,
  ),
  supportRide(
    'trp_3',
    to: 'Arlanda Airport, Terminal 5',
    at: DateTime(2026, 12, 18, 8, 10),
    price: 522,
  ),
  supportRide('trp_4', at: DateTime(2026, 12, 2, 9, 20), price: 245),
];

const supportFirstText =
    'Ride type: Movera\n'
    'Date and time: Mon, 21 Dec · 21:38\n'
    'From: Sergels torg 1, 111 57 Stockholm\n'
    'To: Odenplan 2, 113 22 Stockholm\n'
    'Price: 3,00 kr\n'
    'Payment: Apple Pay\n'
    '\n'
    'I lost my phone';

/// [SupportServer] with tickets that look like the owner's pictures.
class RideTicketServer extends SupportServer {
  List<Map<String, Object?>> list = const [];
  Map<String, Object?> more = const {
    'subject': 'Lost item · Movera · Mon, 21 Dec · 21:38',
    'category': 'lost_item',
  };

  void write(String text) => (messages['tkt_1'] ??= []).add({
    'messageId': 'm${messages['tkt_1']!.length}',
    'from': 'rider',
    'text': text,
    'at': '2026-12-22T10:00:00Z',
  });

  @override
  Map<String, Object?> ticket(String id) => {...super.ticket(id), ...more};
}

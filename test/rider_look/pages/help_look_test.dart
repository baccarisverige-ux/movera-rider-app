import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/saved_places/application/saved_places_controller.dart';
import 'package:movera_rider/features/saved_places/domain/saved_place.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import 'page_look.dart';

final _rides = [
  SupportRide(
    id: 'ondemand-trp_1',
    title: 'Till Odenplan',
    when: DateTime(2026, 10, 26, 22, 32),
    price: 54,
    image: 'assets/images/rides/movera.webp',
  ),
  SupportRide(
    id: 'ondemand-trp_2',
    title: 'Till Slussen',
    when: DateTime(2026, 10, 25, 9, 5),
    price: 120,
    image: 'assets/images/rides/movera.webp',
  ),
];

class _Places extends HomeAddressRepository {
  HomeAddressSnapshot snapshot = HomeAddressSnapshot();

  @override
  Future<HomeAddressSnapshot> load() async => snapshot;

  @override
  Future<void> save(HomeAddressSnapshot data) async => snapshot = data;
}

late SavedPlacesController _places;

Future<void> _savePlaces() async {
  _places = SavedPlacesController(store: _Places());
  await _places.hydrate();
  for (final (kind, title, line) in [
    ('home', 'Home', 'Exempelgatan 1, Stockholm'),
    ('gym', 'Gym', 'Exempelgatan 5, Stockholm'),
  ]) {
    await _places.save(
      PlaceShortcut(id: kind, title: title, subtitle: line, kind: kind),
    );
  }
}

/// The feed as `GET /notifications` answers it.
Widget _feed({bool empty = false}) {
  final store = NotificationsRepository(now: () => DateTime(2026, 11, 2, 12));
  if (!empty) {
    store.syncServer({
      'items': [
        for (final (id, kind, title, body, at, read) in [
          (
            '1',
            PushPayload.supportReplyKind,
            'Support has answered',
            'Open the conversation to read the answer.',
            '2026-11-02T10:55:00Z',
            false,
          ),
          (
            '2',
            'refund',
            'Refund',
            '45 kr back on your ride',
            '2026-11-02T08:30:00Z',
            false,
          ),
          (
            '3',
            'trip_update',
            'Driver found',
            'Your driver is on the way.',
            '2026-11-01T10:00:00Z',
            true,
          ),
          (
            '4',
            'card_debt_paid',
            'Payment received',
            '50 kr is paid.',
            '2026-10-31T10:00:00Z',
            true,
          ),
        ])
          {
            'notificationId': id,
            'kind': kind,
            'title': title,
            'body': body,
            'at': at,
            'read': read,
          },
      ],
    });
  }
  return NotificationScreen(
    controller: NotificationsController(store: store),
    readRides: (_) async => RideHistoryPage([
      if (!empty) ...[
        _ride('trp_1', DateTime(2026, 11, 2, 9, 10), 259),
        _ride('trp_2', DateTime(2026, 10, 31, 17, 45), 189),
      ],
    ]),
  );
}

Reservation _ride(String id, DateTime ended, double price) => Reservation(
  reservationId: 'ondemand-$id',
  createdAt: ended,
  scheduledPickupAt: ended,
  pickup: const ReservationPlace(label: 'Odenplan'),
  destination: const ReservationPlace(label: 'Slussen'),
  categoryId: 'movera',
  categoryName: 'Movera',
  categoryImage: 'assets/images/rides/movera.webp',
  price: price,
  paymentMethod: 'Cash',
  status: ReservationStatus.completed,
);

/// Under one of the page's chips.
LookPage _section(String name, {bool empty = false}) => LookPage(
  'notification_$name${empty ? '_empty' : ''}',
  () => _feed(empty: empty),
  sky: LookPage.fixed,
  after: (tester) async {
    final chip = find.byKey(ValueKey('notice-chip-$name'));
    await tester.ensureVisible(chip);
    await tester.pump();
    await tester.tap(chip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  },
);

void main() => lookTests([
  LookPage(
    'help',
    () => SupportHome(loadRides: () async => _rides),
    sky: LookPage.fixed,
  ),
  LookPage(
    'help_failed',
    () => SupportHome(loadRides: () async => throw StateError('offline')),
    sky: LookPage.fixed,
  ),
  LookPage(
    'safety',
    () => SafetyHub(
      controller: SafetyController(
        session: SafetyStore(
          local: PreferencesSafetyLocalDataSource(memoryOnly: true),
        ),
      ),
    ),
    sky: LookPage.fixed,
  ),
  LookPage(
    'greener',
    () => HelpArticle(
      title: L10n.current.menuGreener,
      body: L10n.current.menuGreenerArticle,
      sticker: RiderSticker.leaf,
    ),
    sky: LookPage.fixed,
  ),
  LookPage(
    'about',
    () => HelpArticle(
      title: L10n.current.menuAboutMovera,
      subtitle: L10n.current.menuAboutBody,
      body: L10n.current.menuAboutArticle,
      sticker: RiderSticker.company,
    ),
    sky: LookPage.fixed,
  ),
  LookPage(
    'saved_places',
    () => SavedPlaces(controller: _places),
    before: _savePlaces,
    sky: LookPage.fixed,
  ),
  LookPage('notification', _feed, sky: LookPage.fixed),
  LookPage('notification_empty', () => _feed(empty: true), sky: LookPage.fixed),
  _section('messages'),
  _section('receipts'),
  _section('messages', empty: true),
  _section('receipts', empty: true),
  _section('promotions', empty: true),
]);

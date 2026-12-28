import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/saved_places/data/server_saved_places.dart';

/// R11.1: the server's list [places] as the phone copy, with the rider's
/// changes that still wait ([waiting]) on top. [local] is the phone copy
/// they were made in, [before] what the server had said when they were made.
///
/// A place that another phone changed or added meanwhile keeps the server's
/// value unless the same place waits here. A waiting new place the server
/// already has (its answer was lost) is not added a second time.
HomeAddressSnapshot withWaiting(
  List<ServerPlace> places,
  PlacePlan waiting,
  HomeAddressSnapshot local, {
  required List<ServerPlace> before,
}) {
  final server = snapshotFor(places, recent: local.recent);
  if (waiting.isEmpty) return server;
  var home = server.home;
  var work = server.work;
  final others = [...server.places];
  final serverCategories = server.categories;
  final categories = serverCategories == null ? null : {...serverCategories};
  final kinds = {for (final p in before) p.placeId: p.kind};
  final idsBefore = kinds.keys.toSet();

  void keepCategory(String kind, String address) {
    final key = placeCategoryKey(kind, address);
    final mine = local.categories?[key];
    if (mine == null) {
      categories?.remove(key);
    } else {
      categories?[key] = mine;
    }
  }

  for (final id in waiting.deletes) {
    switch (kinds[id]) {
      case 'home':
        home = null;
      case 'work':
        work = null;
      default:
        others.removeWhere((p) => p['id'] == id);
    }
  }
  for (final update in waiting.updates) {
    final mine = _entry(local, update.placeId, update.body);
    final at = others.indexWhere((p) => p['id'] == update.placeId);
    at < 0 ? others.add(mine) : others[at] = mine;
    keepCategory('other', mine['address']!);
  }
  for (final create in waiting.creates) {
    final address = _address(create.body);
    switch (create.body['kind']) {
      case 'home':
        home = address;
        keepCategory('home', address);
      case 'work':
        work = address;
        keepCategory('work', address);
      default:
        final there = places.any(
          (p) =>
              !idsBefore.contains(p.placeId) &&
              p.kind == 'other' &&
              p.label == create.body['label'] &&
              p.type == create.body['type'] &&
              p.address.trim() == address,
        );
        if (!there) others.add(_entry(local, create.localId, create.body));
        keepCategory('other', address);
    }
  }
  return HomeAddressSnapshot(
    home: home,
    work: work,
    recent: local.recent,
    places: others,
    categories: categories,
  );
}

/// [local] with the server's id on each new place it just saved.
HomeAddressSnapshot withServerIds(
  HomeAddressSnapshot local,
  Map<PlaceCreate, String> newIds,
) {
  if (newIds.isEmpty) return local;
  final left = Map.of(newIds);
  return HomeAddressSnapshot(
    home: local.home,
    work: local.work,
    recent: local.recent,
    recentPoints: local.recentPoints,
    places: [
      for (final place in local.places)
        switch (_takeId(left, place)) {
          final id? => {...place, 'id': id},
          null => place,
        },
    ],
    categories: local.categories,
  );
}

String? _takeId(Map<PlaceCreate, String> left, Map<String, String> place) {
  final id = (place['id'] ?? '').trim();
  for (final create in left.keys) {
    final same = create.localId == null
        ? id.isEmpty && (place['address'] ?? '').trim() == _address(create.body)
        : id == create.localId;
    if (same) return left.remove(create);
  }
  return null;
}

String _address(Map<String, dynamic> body) =>
    (body['place'] as Map)['address'] as String;

/// The phone's own entry [id], else one made of what was to be sent.
Map<String, String> _entry(
  HomeAddressSnapshot local,
  String? id,
  Map<String, dynamic> body,
) {
  for (final place in local.places) {
    if (id != null && (place['id'] ?? '').trim() == id) return place;
  }
  return {
    'id': ?id,
    'title': body['label'] as String,
    'type': body['type'] as String? ?? 'other',
    'address': _address(body),
  };
}

import 'dart:async';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// BASE B13 (contract v0.18.26 §47, `contract.json#phoneDataToServer`;
/// owner 2026-11-03 "Phone-only data: Yes, all to server"): the rider's
/// saved places live on the server. The phone keeps a copy only to show
/// something offline.
///
/// - [sync] (after sign-in and at launch with a session): the first time on
///   this account it uploads the places the phone kept before
///   (`POST /rider/places/import`, applied once by the server), then reads
///   `GET /rider/places` and writes them to the phone copy. Home and Saved
///   Places follow the phone copy's change stream, so no screen changes.
/// - Every later change of the phone copy (Home or Saved Places) is sent as
///   the difference to what the server last said: POST a new place, PUT a
///   changed one, DELETE a removed one. Home and Work are one slot each.
class ServerSavedPlaces {
  ServerSavedPlaces({required ApiClient api, HomeAddressRepository? store})
    : _api = api,
      _store = store ?? HomeAddressRepository();

  final ApiClient _api;
  final HomeAddressRepository _store;

  /// Set once this account's phone places were uploaded (a `movera_` key, so
  /// sign-out removes it with the rest of the rider's data).
  static const uploadedKey = 'movera_saved_places_uploaded';
  static const _path = '/api/v1/rider/places';

  /// LIVE-23: a place was refused, over the country's number (wired by the
  /// app, see `AppScope`).
  static void Function() onTooMany = () {};

  /// What the server holds, by placeId; null until the first read.
  Map<String, ServerPlace>? _known;

  /// The first contract version whose server answers
  /// `SavedPlace.preferredCategoryId`.
  static const categorySince = '0.18.129';

  /// The server's contract version (`GET /healthz` `contract`), read once
  /// per sign-in; null until read or when it could not be read.
  String? _serverContract;

  /// Contract v0.18.129: whether this server answers
  /// `SavedPlace.preferredCategoryId`. Decided by the server's contract
  /// version, so a rider with no places yet (the first save) is asked too;
  /// a stored place that carries the field also proves it. An older server
  /// never sends it, so the rider app neither asks nor sends a fixed
  /// category there.
  bool get supportsPreferredCategory =>
      contractAtLeast(_serverContract, categorySince) ||
      (_known?.values.any((p) => p.hasCategoryField) ?? false);
  StreamSubscription<void>? _watch;
  Future<void> _queue = Future<void>.value();

  /// Pull (with the one-time upload), then keep sending phone changes.
  Future<void> sync() {
    _watch ??= _store.changes.listen((_) => _enqueue(_push));
    return _enqueue(_pull);
  }

  /// Completes when every queued pull and push is done (tests).
  Future<void> get idle => _queue;

  /// Sign-out: forget what the server said and stop sending.
  void reset() {
    _signIn++;
    _known = null;
    _serverContract = null;
    unawaited(_watch?.cancel());
    _watch = null;
  }

  Future<void> _enqueue(Future<void> Function() step) {
    final next = _queue.then((_) => step()).catchError((Object error) {
      // Offline or refused: the phone copy stays; the next sync tries again.
      AppLog.warning(
        'saved_places.sync_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    });
    _queue = next;
    return next;
  }

  Future<void> _readServerContract() async {
    if (_serverContract != null) return;
    try {
      final health = await _api.get('/healthz');
      final contract = health['contract'];
      if (contract is String) _serverContract = contract;
    } catch (_) {
      // Unknown: treated as an older server until a place shows the field.
    }
  }

  /// L-LATE-ANSWERS-ALL: raised only by [reset] (a sign-out). A pull
  /// notes it when it begins; an answer of an older sign-in is neither
  /// kept nor stored on the phone.
  int _signIn = 0;

  Future<void> _pull() async {
    final signIn = _signIn;
    await _readServerContract();
    final prefs = await PreferencesStore.load();
    Map<String, dynamic> answer;
    if (signIn != _signIn) return;
    if (prefs.getString(uploadedKey) != '1') {
      final local = await _store.load();
      // L 3b: nothing of a signed-out rider goes up.
      if (signIn != _signIn) return;
      answer = await _api.post(
        '$_path/import',
        body: {'items': requestsFor(local)},
      );
      // Not the next rider's flag either: their own places still go up.
      if (signIn != _signIn) return;
      await prefs.setString(uploadedKey, '1');
    } else {
      answer = await _api.get(_path);
    }
    if (signIn != _signIn) return;
    final places = ServerPlace.listFrom(answer);
    _known = {for (final p in places) p.placeId: p};
    final local = await _store.load();
    // H: a sign-out during that phone read stores nothing either.
    if (signIn != _signIn) return;
    await _store.save(snapshotFor(places, recent: local.recent));
  }

  /// L-PLACES-PUSH-GAP: a push notes the sign-in it began under; after a
  /// sign-out it sends nothing more of the signed-out rider's changes and
  /// stores nothing on the phone.
  Future<void> _push() async {
    final signIn = _signIn;
    bool signedOut() => signIn != _signIn;
    final known = _known;
    if (known == null) return;
    final local = await _store.load();
    if (signedOut()) return;
    final plan = planChanges(
      known.values.toList(),
      local,
      sendCategory: supportsPreferredCategory,
    );
    if (plan.isEmpty) return;
    for (final id in plan.deletes) {
      if (signedOut()) return;
      await _api.delete('$_path/${Uri.encodeComponent(id)}');
      known.remove(id);
    }
    for (final change in plan.updates) {
      if (signedOut()) return;
      final saved = ServerPlace.from(
        await _api.put(
          '$_path/${Uri.encodeComponent(change.placeId)}',
          body: change.body,
        ),
      );
      if (saved != null) known[saved.placeId] = saved;
    }
    var newIds = false;
    var refused = false;
    for (final create in plan.creates) {
      if (signedOut()) return;
      final Map<String, dynamic> answer;
      try {
        answer = await _api.post(_path, body: create.body);
      } on ApiError catch (error) {
        if (error.reason != 'too_many_places') rethrow;
        refused = true;
        continue;
      }
      final saved = ServerPlace.from(answer);
      if (saved == null) continue;
      known.removeWhere((_, p) => p.kind != 'other' && p.kind == saved.kind);
      known[saved.placeId] = saved;
      if (saved.kind == 'other') newIds = true;
    }
    // A new custom place takes the server's id on the phone too, so the
    // next change of it is a PUT, not a second place. A refused place goes
    // from the phone too: it was not saved, and would be asked for again.
    if (signedOut()) return;
    if (newIds || refused) {
      await _store.save(
        snapshotFor(known.values.toList(), recent: local.recent),
      );
    }
    if (refused) onTooMany();
  }
}

/// Whether the dotted version [version] is at least [min] (missing or
/// malformed: false).
bool contractAtLeast(String? version, String min) {
  List<int>? parts(String? v) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(v ?? '');
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  final have = parts(version);
  final need = parts(min);
  if (have == null || need == null) return false;
  for (var i = 0; i < 3; i++) {
    if (have[i] != need[i]) return have[i] > need[i];
  }
  return true;
}

/// One saved place as the server sends it.
class ServerPlace {
  const ServerPlace({
    required this.placeId,
    required this.kind,
    required this.label,
    required this.address,
    this.type,
    this.preferredCategoryId,
    this.hasCategoryField = false,
  });

  final String placeId;

  /// v0.18.129: the place's fixed ride category (null = none).
  final String? preferredCategoryId;

  /// Whether the server sent `preferredCategoryId` at all (an older server
  /// does not).
  final bool hasCategoryField;

  /// home | work | other.
  final String kind;
  final String label;
  final String address;
  final String? type;

  static ServerPlace? from(Map<String, dynamic> json) {
    final id = json['placeId'];
    final kind = json['kind'];
    final label = json['label'];
    final place = json['place'];
    final address = place is Map ? place['address'] : null;
    if (id is! String || kind is! String || label is! String) return null;
    if (address is! String || address.trim().isEmpty) return null;
    final type = json['type'];
    final category = json['preferredCategoryId'];
    return ServerPlace(
      placeId: id,
      kind: kind,
      label: label,
      address: address,
      type: type is String ? type : null,
      preferredCategoryId: category is String && category.isNotEmpty
          ? category
          : null,
      hasCategoryField: json.containsKey('preferredCategoryId'),
    );
  }

  static List<ServerPlace> listFrom(Map<String, dynamic> page) {
    final items = page['items'];
    if (items is! List) return const <ServerPlace>[];
    return [
      for (final item in items)
        if (item is Map<String, dynamic> && ServerPlace.from(item) != null)
          ServerPlace.from(item)!,
    ];
  }
}

final RegExp _typePattern = RegExp(r'^[a-z][a-z0-9_-]{0,31}$');

/// The phone's word for a custom place, as the server takes it.
String? serverTypeFor(String? type) {
  final clean = (type ?? '').trim().toLowerCase();
  return _typePattern.hasMatch(clean) ? clean : null;
}

Map<String, dynamic> _body({
  required String label,
  required String kind,
  required String address,
  String? type,
}) {
  final cleanLabel = label.trim().isEmpty ? (type ?? kind) : label.trim();
  return {
    'label': cleanLabel.length > 80 ? cleanLabel.substring(0, 80) : cleanLabel,
    'kind': kind,
    if (kind == 'other' && serverTypeFor(type) != null)
      'type': serverTypeFor(type),
    'place': {'address': address.trim()},
  };
}

/// The phone's places as `SavedPlaceRequest`s (the one-time upload).
List<Map<String, dynamic>> requestsFor(HomeAddressSnapshot local) => [
  if ((local.home ?? '').trim().isNotEmpty)
    _body(label: L10n.current.placeHome, kind: 'home', address: local.home!),
  if ((local.work ?? '').trim().isNotEmpty)
    _body(label: L10n.current.placeWork, kind: 'work', address: local.work!),
  for (final place in local.places)
    if ((place['address'] ?? '').trim().isNotEmpty)
      _body(
        label: place['title'] ?? '',
        kind: 'other',
        type: place['type'],
        address: place['address']!,
      ),
];

/// The server's places as the phone copy (custom places keep the server id).
HomeAddressSnapshot snapshotFor(
  List<ServerPlace> places, {
  List<String> recent = const <String>[],
}) {
  String? home;
  String? work;
  final others = <Map<String, String>>[];
  final categories = <String, String>{};
  for (final p in places) {
    final category = p.preferredCategoryId;
    if (category != null) {
      categories[placeCategoryKey(p.kind, p.address)] = category;
    }
    if (p.kind == 'home') {
      home = p.address;
    } else if (p.kind == 'work') {
      work = p.address;
    } else {
      others.add({
        'id': p.placeId,
        'title': p.label,
        'type': p.type ?? 'other',
        'address': p.address,
      });
    }
  }
  return HomeAddressSnapshot(
    home: home,
    work: work,
    recent: recent,
    places: others,
    // An older server knows no categories: the phone keeps its own.
    categories: places.any((p) => p.hasCategoryField) ? categories : null,
  );
}

class PlaceCreate {
  const PlaceCreate(this.body, {this.localId});
  final Map<String, dynamic> body;
  final String? localId;
}

class PlaceUpdate {
  const PlaceUpdate(this.placeId, this.body);
  final String placeId;
  final Map<String, dynamic> body;
}

class PlacePlan {
  const PlacePlan({
    this.creates = const [],
    this.updates = const [],
    this.deletes = const [],
  });
  final List<PlaceCreate> creates;
  final List<PlaceUpdate> updates;
  final List<String> deletes;
  bool get isEmpty => creates.isEmpty && updates.isEmpty && deletes.isEmpty;
}

/// What to send so the server matches the phone copy [local], given what the
/// server last said ([known]).
///
/// [sendCategory] (contract v0.18.129, the server answers the field): a
/// place whose fixed category on the phone differs from the server's is
/// sent with `preferredCategoryId`; otherwise the field is never sent.
PlacePlan planChanges(
  List<ServerPlace> known,
  HomeAddressSnapshot local, {
  bool sendCategory = false,
}) {
  final categories = local.categories ?? const <String, String>{};
  String? wanted(String kind, String address) =>
      categories[placeCategoryKey(kind, address)];
  final creates = <PlaceCreate>[];
  final updates = <PlaceUpdate>[];
  final deletes = <String>[];
  for (final slot in const ['home', 'work']) {
    final address = (slot == 'home' ? local.home : local.work)?.trim() ?? '';
    final server = known.where((p) => p.kind == slot).firstOrNull;
    final category = wanted(slot, address);
    final categoryChanged =
        sendCategory &&
        server != null &&
        server.preferredCategoryId != category;
    if (address.isEmpty) {
      if (server != null) deletes.add(server.placeId);
    } else if (server == null ||
        server.address.trim() != address ||
        categoryChanged) {
      creates.add(
        PlaceCreate({
          ..._body(
            label: slot == 'home'
                ? L10n.current.placeHome
                : L10n.current.placeWork,
            kind: slot,
            address: address,
          ),
          // v0.18.129: a POST that replaces home / work keeps the stored
          // category when the field is left out.
          if (sendCategory && (categoryChanged || category != null))
            'preferredCategoryId': category,
        }),
      );
    }
  }
  final others = {
    for (final p in known)
      if (p.kind == 'other') p.placeId: p,
  };
  final kept = <String>{};
  for (final place in local.places) {
    final address = (place['address'] ?? '').trim();
    if (address.isEmpty) continue;
    final id = (place['id'] ?? '').trim();
    final body = _body(
      label: place['title'] ?? '',
      kind: 'other',
      type: place['type'],
      address: address,
    );
    final server = others[id];
    final category = wanted('other', address);
    if (server == null) {
      creates.add(
        PlaceCreate({
          ...body,
          if (sendCategory && category != null) 'preferredCategoryId': category,
        }, localId: id.isEmpty ? null : id),
      );
      continue;
    }
    kept.add(id);
    final categoryChanged =
        sendCategory && server.preferredCategoryId != category;
    if (server.address.trim() != address ||
        server.label != body['label'] ||
        server.type != body['type'] ||
        categoryChanged) {
      updates.add(
        PlaceUpdate(id, {
          ...body,
          if (categoryChanged) 'preferredCategoryId': category,
        }),
      );
    }
  }
  for (final id in others.keys) {
    if (!kept.contains(id)) deletes.add(id);
  }
  return PlacePlan(creates: creates, updates: updates, deletes: deletes);
}

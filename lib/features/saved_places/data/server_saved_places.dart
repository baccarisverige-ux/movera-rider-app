import 'dart:async';
import 'dart:convert';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/saved_places/data/waiting_places.dart';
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
/// - R11.1: a change that did not reach the server waits. What the server
///   last said is kept on the phone beside the copy, so the difference is
///   known after a restart too. A read puts the waiting changes on top of
///   the server's list and sends them; it never overwrites them. While one
///   waits the app tries again by itself ([retryAfter]).
class ServerSavedPlaces {
  ServerSavedPlaces({
    required ApiClient api,
    HomeAddressRepository? store,
    this.retryAfter = const [
      Duration(seconds: 10),
      Duration(seconds: 30),
      Duration(minutes: 1),
    ],
  }) : _api = api,
       _store = store ?? HomeAddressRepository();

  /// How long to wait before a failed send is tried again; the last one
  /// repeats until it is sent.
  final List<Duration> retryAfter;

  final ApiClient _api;
  final HomeAddressRepository _store;

  /// Set once this account's phone places were uploaded (a `movera_` key, so
  /// sign-out removes it with the rest of the rider's data).
  static const uploadedKey = 'movera_saved_places_uploaded';
  static const _path = '/api/v1/rider/places';

  /// LIVE-23: a place was refused, over the country's number (wired by the
  /// app, see `AppScope`).
  static void Function() onTooMany = () {};

  /// R11.1: the server refused a change for good, so its own value shows
  /// again. [removed] is the place's name when a removal was refused, else
  /// null (wired by the app, see `AppScope`).
  static void Function({String? removed}) onRefused = ({removed}) {};

  /// What the server last said, by placeId; null until the first read ever
  /// on this account (kept on the phone under [serverCopyKey]).
  Map<String, ServerPlace>? _known;

  /// R11.1: what the server last said (a `movera_` key, so sign-out removes
  /// it with the rest). What differs from it on the phone has not been sent.
  static const serverCopyKey = 'movera_saved_places_server';

  /// The last send did not come through: it may or may not have reached the
  /// server, so the server's list is read before anything is sent again.
  bool _unsure = false;
  Timer? _retry;
  int _tries = 0;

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
    _unsure = false;
    _stopRetry();
    _serverContract = null;
    unawaited(_watch?.cancel());
    _watch = null;
  }

  Future<void> _enqueue(Future<void> Function() step) {
    final signIn = _signIn;
    final next = _queue.then((_) => step()).catchError((Object error) async {
      // Not sent or not read: the phone copy stays and what waits in it is
      // tried again.
      AppLog.warning(
        'saved_places.sync_failed',
        extra: {'error': error.runtimeType.toString()},
      );
      if (_mayPass(error) && await _somethingWaits() && signIn == _signIn) {
        _retryLater();
      }
    });
    _queue = next;
    return next;
  }

  void _stopRetry() {
    _retry?.cancel();
    _retry = null;
    _tries = 0;
  }

  void _retryLater() {
    if (retryAfter.isEmpty) return;
    final wait = _tries < retryAfter.length
        ? retryAfter[_tries]
        : retryAfter.last;
    _tries++;
    _retry?.cancel();
    _retry = Timer(wait, () => _enqueue(_pull));
  }

  Future<bool> _somethingWaits() async {
    final known = _known;
    if (known == null) return false;
    final from = known.values.toList();
    return !_changesSince(from, await _store.load()).isEmpty;
  }

  /// No network, no answer, a busy server: worth trying again by itself.
  static bool _mayPass(Object error) => error is! ApiError || error.isRetryable;

  /// The server read the change and said no; asking again gives the same.
  /// Signed out, blocked, or an app too old (401, 403, 426) say nothing
  /// about the place: the change waits.
  static bool _isRefusal(ApiError error) {
    final status = error.statusCode ?? 0;
    return status >= 400 &&
        status < 500 &&
        !error.isRetryable &&
        !error.isAuthenticationFailure &&
        status != 426;
  }

  /// The phone's changes since the server said [from].
  PlacePlan _changesSince(List<ServerPlace> from, HomeAddressSnapshot local) =>
      planChanges(
        from,
        local,
        // A category the phone kept while the server knew none is not a
        // change by the rider.
        sendCategory:
            supportsPreferredCategory &&
            (from.isEmpty || from.any((p) => p.hasCategoryField)),
      );

  /// What the server last said, from the phone after a restart.
  Future<void> _recall(PreferencesStore prefs, int signIn) async {
    if (_known != null) return;
    final raw = prefs.getString(serverCopyKey);
    if (raw == null) return;
    try {
      final places = ServerPlace.listFrom({'items': jsonDecode(raw)});
      if (signIn == _signIn) _known = {for (final p in places) p.placeId: p};
    } on FormatException {
      // Unreadable: as on an account not read yet.
    }
  }

  Future<void> _remember(int signIn) async {
    final prefs = await PreferencesStore.load();
    final known = _known;
    if (signIn != _signIn || known == null) return;
    await prefs.setString(
      serverCopyKey,
      jsonEncode([for (final p in known.values) p.toJson()]),
    );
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
    final prefs = await PreferencesStore.load();
    if (signIn != _signIn) return;
    // Before the first request: a change made while it fails is known too.
    await _recall(prefs, signIn);
    await _readServerContract();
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
    final local = await _store.load();
    // H: a sign-out during that phone read stores nothing either.
    if (signIn != _signIn) return;
    // R11.1: what still waits goes on top of the server's list.
    final before = _known?.values.toList();
    final waiting = before == null
        ? const PlacePlan()
        : _changesSince(before, local);
    _known = {for (final p in places) p.placeId: p};
    _unsure = false;
    await _store.save(
      withWaiting(places, waiting, local, before: before ?? const []),
    );
    // After the phone copy: a stop in between keeps the changes waiting.
    await _remember(signIn);
    if (!waiting.isEmpty) await _push();
    if (signIn == _signIn) _stopRetry();
  }

  /// L-PLACES-PUSH-GAP: a push notes the sign-in it began under; after a
  /// sign-out it sends nothing more of the signed-out rider's changes and
  /// stores nothing on the phone.
  Future<void> _push() async {
    final signIn = _signIn;
    bool signedOut() => signIn != _signIn;
    // Read first: a change whose answer was lost may be there already. The
    // read sends what waits.
    if (_unsure) return _pull();
    final known = _known;
    if (known == null) return;
    final local = await _store.load();
    if (signedOut()) return;
    final plan = _changesSince(known.values.toList(), local);
    if (plan.isEmpty) return;
    final refused = <Object>{};
    final newIds = <PlaceCreate, String>{};
    var tooMany = false;
    String? notRemoved;
    var notSaved = false;
    Object? failed;
    StackTrace? failedAt;

    Future<void> create(PlaceCreate create) async {
      final Map<String, dynamic> answer;
      try {
        answer = await _api.post(_path, body: create.body);
      } on ApiError catch (error) {
        if (!_isRefusal(error)) rethrow;
        refused.add(create);
        if (error.reason == 'too_many_places') {
          tooMany = true;
        } else {
          notSaved = true;
        }
        return;
      }
      if (signedOut()) return;
      final saved = ServerPlace.from(answer);
      if (saved == null) return;
      known.removeWhere((_, p) => p.kind != 'other' && p.kind == saved.kind);
      known[saved.placeId] = saved;
      if (saved.kind == 'other') newIds[create] = saved.placeId;
      await _remember(signIn);
    }

    try {
      for (final id in plan.deletes) {
        if (signedOut()) return;
        try {
          await _api.delete('$_path/${Uri.encodeComponent(id)}');
        } on ApiError catch (error) {
          // Gone already (removed on another phone): that is what was asked.
          if (error.statusCode != 404) {
            if (!_isRefusal(error)) rethrow;
            refused.add(id);
            notRemoved = known[id]?.label ?? '';
            continue;
          }
        }
        if (signedOut()) return;
        known.remove(id);
        await _remember(signIn);
      }
      for (final change in plan.updates) {
        if (signedOut()) return;
        final Map<String, dynamic> answer;
        try {
          answer = await _api.put(
            '$_path/${Uri.encodeComponent(change.placeId)}',
            body: change.body,
          );
        } on ApiError catch (error) {
          if (error.statusCode == 404) {
            // Removed on another phone: the rider's edit saves it again.
            known.remove(change.placeId);
            await create(PlaceCreate(change.body, localId: change.placeId));
            continue;
          }
          if (!_isRefusal(error)) rethrow;
          refused.add(change);
          notSaved = true;
          continue;
        }
        if (signedOut()) return;
        final saved = ServerPlace.from(answer);
        if (saved != null) known[saved.placeId] = saved;
        await _remember(signIn);
      }
      for (final change in plan.creates) {
        if (signedOut()) return;
        await create(change);
      }
    } catch (error, stack) {
      failed = error;
      failedAt = stack;
      _unsure = true;
    }
    // A new custom place takes the server's id on the phone too, so the
    // next change of it is a PUT, not a second place. A refused change goes
    // back to the server's value: it was not saved, and would be asked for
    // again. What was not sent, or changed meanwhile, stays.
    if (signedOut()) return;
    if (newIds.isNotEmpty || refused.isNotEmpty) {
      final now = withServerIds(await _store.load(), newIds);
      if (signedOut()) return;
      final server = known.values.toList();
      final left = _changesSince(server, now).without(refused);
      await _store.save(withWaiting(server, left, now, before: server));
    }
    if (signedOut()) return;
    if (tooMany) onTooMany();
    if (notRemoved != null) {
      onRefused(removed: notRemoved);
    } else if (notSaved) {
      onRefused();
    }
    if (failed != null) Error.throwWithStackTrace(failed, failedAt!);
    _stopRetry();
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

  /// As the server sends it, for the copy kept on the phone.
  Map<String, dynamic> toJson() => {
    'placeId': placeId,
    'kind': kind,
    'label': label,
    'type': ?type,
    'place': {'address': address},
    if (hasCategoryField) 'preferredCategoryId': preferredCategoryId,
  };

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

  /// This plan without the changes the server [refused]: a placeId for a
  /// removal, else the create or update that was sent. One the rider has
  /// changed since is another change and stays.
  PlacePlan without(Set<Object> refused) {
    if (refused.isEmpty) return this;
    // A new place is the same one with or without its category in the body.
    String asSent(PlaceCreate c) => jsonEncode([
      c.localId,
      {...c.body}..remove('preferredCategoryId'),
    ]);
    final bodies = {
      for (final r in refused)
        if (r is PlaceCreate) asSent(r),
      for (final r in refused)
        if (r is PlaceUpdate) jsonEncode([r.placeId, r.body]),
    };
    return PlacePlan(
      creates: [
        for (final c in creates)
          if (!bodies.contains(asSent(c))) c,
      ],
      updates: [
        for (final u in updates)
          if (!bodies.contains(jsonEncode([u.placeId, u.body]))) u,
      ],
      deletes: [
        for (final id in deletes)
          if (!refused.contains(id)) id,
      ],
    );
  }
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

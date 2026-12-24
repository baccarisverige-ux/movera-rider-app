import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/destination_search/application/compact_address.dart';
import 'package:movera_rider/features/destination_search/application/place_road_km.dart';
import 'package:movera_rider/features/guest_booking/presentation/for_me_pill.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/application/destination_search_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_route_location_badge.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_layout.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

part 'route_picker_chips.dart';
part 'route_picker_map_bar.dart';
part 'route_picker_fields.dart';
part 'route_picker_rows.dart';

/// What the rider picked on [RoutePickerPage].
/// Thrown by the page's `onFinish` when the route could not be prepared
/// because Movera could not be reached or did not answer in time (offline,
/// a timeout, a 5xx while the server wakes). The page stays open and says
/// so with Try again; nothing is navigated. A route that is simply not
/// found is not this: `onFinish` returns null for it.
class RouteLookupFailed implements Exception {
  const RouteLookupFailed();

  @override
  String toString() => 'RouteLookupFailed';
}

class RoutePickerSelection {
  const RoutePickerSelection({
    required this.pickup,
    required this.destination,
    required this.stops,
    this.pickupPoint,
    this.destinationPoint,
    this.stopPoints = const [],
  });

  final String pickup;
  final GeoPoint? pickupPoint;
  final String destination;
  final GeoPoint? destinationPoint;
  final List<String> stops;

  /// The point of each of [stops], in the same order; null where the stop
  /// has none yet (typed, not picked) and must be located from its address.
  final List<GeoPoint?> stopPoints;
}

/// A point the rider placed on the map from inside the picker.
class RoutePickerMapPick {
  const RoutePickerMapPick({required this.address, required this.point});
  final String address;
  final GeoPoint point;
}

/// Full-screen "Where to?": pickup, optional stops and destination, with
/// address suggestions while typing. Tapping a real address moves on — there
/// is no Next button.
class RoutePickerPage extends StatefulWidget {
  /// rider-u86: how long typing must pause before suggestions are asked.
  static const suggestDebounce = Duration(milliseconds: 300);

  const RoutePickerPage({
    super.key,
    required this.pickupAddress,
    this.pickupUpdates,
    required this.destinationAddress,
    this.destinationPoint,
    required this.stops,
    this.stopPoints = const [],
    required this.stopsSupported,
    required this.initialField,
    required this.capture,
    required this.here,
    required this.homeAddress,
    required this.workAddress,
    this.savedPlaces = const [],
    this.pageTitle,
    this.showPlaceChips,
    this.pickupLocked = false,
    this.driverOnTheWay = true,
    this.openWithNewStop = false,
    this.finishLabel,
    required this.recent,
    this.recentPoints = const {},
    this.onSetFavourite,
    this.guestBooking,
    required this.onPickOnMap,
    required this.onFinish,
    this.airports,
    this.destinationSearch,
    this.onReady,
    this.idleWhen,
  });

  /// Matrix 2026-12-15 (owner: "one WRONG screen appearing first"): when
  /// set, a finished route is handed here and this screen stays, busy,
  /// until the next screen covers it (the caller removes it then); Home
  /// never shows between Plan your ride and the categories. Null: pop
  /// with the route, as before.
  final ValueChanged<Map<String, dynamic>>? onReady;

  /// Fable (D): fires once the next screen fully covers this busy one; it
  /// is idle again, unseen, so a Back from that screen shows no spinner.
  final Listenable? idleWhen;

  /// The address suggestions; null = the app's
  /// ([AppScope.destinationSearch]). Tests pass Google-like suggestions.
  final DestinationSearchController? destinationSearch;

  /// AIRPORT-TERMINAL (contract v0.18.224): the enabled airports; null =
  /// the app's ([AppScope.airports]).
  final AirportRepository? airports;

  /// The rider's exact pickup address, or null while it is still unknown.
  final String? pickupAddress;

  /// Owner 2026-11-17: the current address as Home finds it. One found
  /// after the picker opened fills From, unless the rider changed From.
  final ValueListenable<String?>? pickupUpdates;
  final String destinationAddress;

  /// rider-u87: the exact points of the route already booked (Change
  /// route), so a swap moves them with their addresses instead of
  /// locating each address again from its text.
  final GeoPoint? destinationPoint;
  final List<String> stops;
  final List<GeoPoint?> stopPoints;
  final bool stopsSupported;
  final String initialField;
  final EarlyInputCapture capture;
  final GeoPoint? here;
  final String? homeAddress;
  final String? workAddress;

  /// The rider's custom places (gym, school…), listed after Home and Work
  /// with the same icons as the Home page.
  final List<SavedPlaceData> savedPlaces;
  final List<String> recent;

  /// The point of each recent that has one, for its distance from [here].
  /// Recents saved before points were kept have none and show no km.
  final Map<String, GeoPoint> recentPoints;

  /// Owner 2026-11-17 ("like the example"): up to ten recents.
  static const maxRecentRows = 10;

  /// Header text; "Change route" while a ride is live.
  final String? pageTitle;

  /// Step 3: the chips row; round 2 (owner A): on by default in every
  /// caller (Plan your ride, Change route, Adjust pickup).
  final bool? showPlaceChips;

  /// The driver is already at the pickup: it is shown but cannot change.
  final bool pickupLocked;

  /// Audit N2: a driver has accepted; false while still searching, so the
  /// lock does not say the driver is on the way.
  final bool driverOnTheWay;

  /// Opens with an empty new stop focused (the "Add stop" entry point).
  final bool openWithNewStop;

  /// Shows a bottom button that runs [onFinish] with the current route, for
  /// screens where the destination is already filled in.
  final String? finishLabel;

  /// Opens the "Set your address" popup; returns the saved address.
  ///
  /// rider-u40: null where no address can be set (Change route in a
  /// live ride): an unset Home or Work row is then not offered at all.
  final Future<String?> Function(String target)? onSetFavourite;

  /// Guest booking R2: the zone's features.guestBooking; null (Change
  /// route, Adjust pickup) = never the "For me" pill.
  final Future<bool>? guestBooking;

  /// Opens "Choose on map" for the pickup or the destination.
  final Future<RoutePickerMapPick?> Function({
    required bool pickup,
    required String address,
  })
  onPickOnMap;

  /// Runs the next booking step; returns the draft to pop with, or null to
  /// stay on this screen.
  final Future<Map<String, dynamic>?> Function(RoutePickerSelection selection)
  onFinish;

  @override
  State<RoutePickerPage> createState() => _RoutePickerPageState();
}

class _RoutePickerPageState extends State<RoutePickerPage> {
  static const Color _ink = Color(0xFF1D252C);
  static const Color _muted = Color(0xFF5C656C);
  static const Color _line = Color(0xFFEEF1F2);
  static const Color _accent = Color(0xFF2D5878);
  static const Color _pickupGreen = Color(0xFF079A60);
  static const Color _destinationBlue = Color(0xFF1769E8);

  /// Q39: the pickup zone's `booking.maxStops` (Admin, per zone); the
  /// contract default until the zone's config is read.
  int _maxStops = ZoneDefaults.maxStops;

  /// The zone [_loadMaxStops] last read, so a new pickup in the same zone
  /// is not read again.
  String? _maxStopsZone;

  Future<void> _loadMaxStops() async {
    final point = _pickupPoint;
    if (point == null) return;
    final zoneId = RiderZones.at(point.latitude, point.longitude).id;
    if (zoneId == _maxStopsZone) return;
    _maxStopsZone = zoneId;
    try {
      final config = await AppScope.instance.riderConfig.forZone(zoneId);
      if (!mounted || _maxStopsZone != zoneId) return;
      setState(() => _maxStops = config.maxStops);
    } catch (_) {
      // The default stays.
    }
  }

  /// Fields show the short "street, city" form; the full geocoder address
  /// is what the booking receives when the rider leaves the text as is.
  /// rider-u85: kept per field. Keyed by the short text, two addresses with
  /// the same short form ('Kyrkvägen 2, Stockholm') expanded to the same,
  /// last-shown full address.
  final Map<TextEditingController, String> _fullAddress = {};

  /// Puts [address] in [field] in its short form, remembering the full one.
  void _show(TextEditingController field, String address) {
    _fullAddress[field] = address.trim();
    field.text = compactAddress(address);
  }

  /// What [field] stands for: its full address while the rider left the
  /// short form as it was shown, else the text as typed.
  String _expand(TextEditingController field) {
    final clean = field.text.trim();
    final full = _fullAddress[field];
    return full != null && compactAddress(full) == clean ? full : clean;
  }

  late final TextEditingController _pickup = _shortField(_knownPickup ?? '');

  /// The current address: the latest from [RoutePickerPage.pickupUpdates],
  /// else the one given at open.
  String? get _knownPickup =>
      widget.pickupUpdates?.value ?? widget.pickupAddress;

  /// What From was last filled with automatically; any other text is the
  /// rider's own and is never replaced.
  late String _autoPickupText = _pickup.text;

  void _onPickupUpdate() {
    final address = widget.pickupUpdates?.value;
    if (!mounted || address == null || address.trim().isEmpty) return;
    if (widget.pickupLocked || _active == 'pickup') return;
    if (_pickup.text != _autoPickupText) return;
    setState(() {
      _show(_pickup, address);
      _autoPickupText = _pickup.text;
    });
  }

  TextEditingController _shortField(String address) {
    final field = TextEditingController();
    _show(field, address);
    return field;
  }

  late final TextEditingController _destination = TextEditingController(
    text: widget.destinationAddress,
  );
  late final List<TextEditingController> _stops = [
    if (widget.stopsSupported)
      for (final stop in widget.stops) TextEditingController(text: stop),
  ];
  final FocusNode _pickupFocus = FocusNode();
  final FocusNode _destinationFocus = FocusNode();

  /// One focus node and one point per stop, built in [initState] from the
  /// stops as they come in (Sentry MOVERA-RIDER-4: built lazily, the first
  /// read could come after a stop was already removed).
  late final List<FocusNode> _stopFocus;
  late final List<GeoPoint?> _stopPoints;

  late String _active = widget.initialField;
  int _activeStop = -1;
  String _query = '';
  List<PlaceSuggestion> _results = const [];

  /// AIRPORT-TERMINAL: the enabled airports (a result inside one that names
  /// an airport shows the plane and the Airport tag).
  AirportRepository? _airportRepo;
  List<AirportPickup> _airports = const [];

  /// rider-u90: the query [_results] answer. They stay on screen while a
  /// longer query is on its way, so Enter checks they are for the text.
  String _resultsQuery = '';
  bool _searching = false;

  /// rider-u82: the last lookup failed; say so instead of "No address found".
  bool _lookupFailed = false;
  bool _showAll = false;
  bool _finishing = false;
  // CHOOSE-MAP-KEYBOARD-DOWN-ONLY (Fable): the Choose on map bar takes taps
  // only once the keyboard inset has been 0 for a whole frame.
  bool _mapBarArmed = false;
  // Last keyboard inset seen and whether it is falling (keyboard closing).
  double _mapBarLastInset = 0;
  bool _mapBarClosing = false;

  /// The rider reordered the route with a swap: the price must be quoted
  /// again, so the bottom button is offered even where it usually is not.
  bool _rerouted = false;
  GeoPoint? _pickupPoint;
  late GeoPoint? _destinationPoint = widget.destinationPoint;
  late String? _home = widget.homeAddress;
  late String? _work = widget.workAddress;

  TextEditingController get _activeController {
    if (_active == 'pickup') return _pickup;
    if (_active == 'stop' && _activeStop >= 0 && _activeStop < _stops.length) {
      return _stops[_activeStop];
    }
    return _destination;
  }

  @override
  void initState() {
    widget.idleWhen?.addListener(_idleAgain);
    super.initState();
    _loadAirports();
    // Sentry MOVERA-RIDER-4: the per-stop lists are built now, from the
    // stops as they come in, so they always match the stops. Built lazily,
    // the first read could come after a stop was already removed, and the
    // lists then disagreed (a RangeError on removing the last stop, or the
    // wrong stop's point).
    _stopFocus = [for (final _ in _stops) FocusNode()];
    _stopPoints = [
      for (var i = 0; i < _stops.length; i++)
        i < widget.stopPoints.length ? widget.stopPoints[i] : null,
    ];
    _pickupPoint = widget.here;
    unawaited(_loadMaxStops());
    // Step 5e: the road km priced per place (prefs only, no network).
    unawaited(
      loadPlaceRoads().then((_) {
        if (mounted) setState(() {});
      }),
    );
    if (widget.openWithNewStop &&
        widget.stopsSupported &&
        _stops.length < _maxStops) {
      _stops.add(TextEditingController());
      _stopFocus.add(FocusNode());
      _stopPoints.add(null);
      _active = 'stop';
      _activeStop = _stops.length - 1;
    } else if (_active == 'pickup' && widget.pickupLocked) {
      _active = 'destination';
    }
    final focus = _active == 'pickup'
        ? _pickupFocus
        : _active == 'stop'
        ? _stopFocus[_activeStop]
        : _destinationFocus;
    // rider-r5-33: set before attach, which applies the letters typed while
    // the sheet opened, so they start a search like any other typing.
    widget.capture.onChanged = _onTyped;
    widget.capture.attach(_activeController, focus);
    // Owner 2026-11-17: cursor and keyboard at once, not after the slide.
    focus.requestFocus();
    widget.pickupUpdates?.addListener(_onPickupUpdate);
    // Opened on a field that already has an address (changing the route of a
    // live ride): typing replaces it instead of adding to its end.
    final prefilled = _activeController;
    if (prefilled.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _activeController != prefilled) return;
        prefilled.selection = TextSelection(
          baseOffset: 0,
          extentOffset: prefilled.text.length,
        );
      });
    }
    for (final node in [_pickupFocus, _destinationFocus]) {
      node.addListener(_onFocusChanged);
    }
  }

  void _idleAgain() {
    // Covered by the next screen: the airport screen over this one leaves.
    _dropAirportRoute();
    if (mounted && _finishing) setState(() => _finishing = false);
  }

  @override
  void dispose() {
    widget.idleWhen?.removeListener(_idleAgain);
    widget.capture.onChanged = null;
    widget.pickupUpdates?.removeListener(_onPickupUpdate);
    _suggestDebounce?.cancel();
    _pickup.dispose();
    _destination.dispose();
    for (final c in _stops) {
      c.dispose();
    }
    _pickupFocus.dispose();
    _destinationFocus.dispose();
    for (final f in _stopFocus) {
      f.dispose();
    }
    super.dispose();
  }

  void _onFocusChanged() {
    if (_pickupFocus.hasFocus && _active != 'pickup') {
      _activate('pickup');
    } else if (_destinationFocus.hasFocus && _active != 'destination') {
      _activate('destination');
    }
  }

  bool get _showChips => widget.showPlaceChips ?? true;

  void _activate(String field, {int stop = -1}) {
    if (field == 'pickup' && widget.pickupLocked) return;
    setState(() {
      _active = field;
      _activeStop = stop;
      _query = '';
      _results = const [];
      _resultsQuery = '';
      _showAll = false;
    });
  }

  void _onTyped(String value) {
    if (_active == 'pickup') _pickupPoint = null;
    if (_active == 'destination') _destinationPoint = null;
    if (_active == 'stop' && _activeStop >= 0 && _activeStop < _stops.length) {
      _stopPoints[_activeStop] = null;
    }
    setState(() {
      _query = value;
      _showAll = false;
      _searching = value.trim().isNotEmpty;
      _lookupFailed = false;
      if (value.trim().isEmpty) _results = const [];
    });
    _suggestDebounce?.cancel();
    if (value.trim().isEmpty) return;
    // rider-u86: one autocomplete request once typing pauses, not one per
    // keystroke (17 POSTs for "Drottninggatan 53").
    _suggestDebounce = Timer(RoutePickerPage.suggestDebounce, () {
      if (!mounted || value != _activeController.text) return;
      unawaited(
        (widget.destinationSearch ?? AppScope.instance.destinationSearch)
            .suggest(
              value,
              near: widget.here,
              onReady: (query, results) {
                if (!mounted || query != _activeController.text) return;
                setState(() {
                  _results = results;
                  _resultsQuery = query;
                  _searching = false;
                  _lookupFailed = false;
                });
              },
              onFailed: (query) {
                if (!mounted || query != _activeController.text) return;
                setState(() {
                  _results = const [];
                  _resultsQuery = query;
                  _searching = false;
                  _lookupFailed = true;
                });
              },
            ),
      );
    });
  }

  Timer? _suggestDebounce;

  void _clear() {
    _activeController.clear();
    _onTyped('');
  }

  /// Q1 (owner, revised): one swap. With stops it swaps the last stop and
  /// the destination only (the pickup never moves, so a locked pickup
  /// does not block it); with no stops it swaps pickup and destination.
  /// Either way the price is quoted again ("See prices").
  void _swap() {
    if (_stops.isNotEmpty) {
      final last = _stops.last;
      final lastText = last.text;
      final lastPoint = _stopPoints.last;
      setState(() {
        _swapFull(last, _destination);
        last.text = _destination.text;
        _stopPoints.last = _destinationPoint;
        _destination.text = lastText;
        // rider-u87: each point moves with its address; only one the
        // picker never had is located from its text.
        _destinationPoint = lastPoint;
        _rerouted = true;
      });
      return;
    }
    if (widget.pickupLocked) return;
    final pickupText = _pickup.text;
    final pickupPoint = _pickupPoint;
    setState(() {
      _swapFull(_pickup, _destination);
      _pickup.text = _destination.text;
      _pickupPoint = _destinationPoint;
      _destination.text = pickupText;
      _destinationPoint = pickupPoint;
      _rerouted = true;
    });
    unawaited(_loadMaxStops());
  }

  /// The full addresses move with their texts.
  void _swapFull(TextEditingController a, TextEditingController b) {
    final fullA = _fullAddress.remove(a);
    final fullB = _fullAddress.remove(b);
    if (fullB != null) _fullAddress[a] = fullB;
    if (fullA != null) _fullAddress[b] = fullA;
  }

  void _loadAirports() {
    try {
      _airportRepo = widget.airports ?? AppScope.instance.airports;
    } catch (_) {
      return;
    }
    unawaited(
      _airportRepo!.enabled().then((list) {
        if (mounted) setState(() => _airports = list);
      }),
    );
  }

  /// Bug 1, phone (TestFlight 126, 2026-12-15): EVERY place the rider taps
  /// (a search row, a Recent, a saved place, Enter) is checked against the
  /// enabled airports, with the list read again when it is still empty (it
  /// loads once, after the first frame, and a slow or failed first read
  /// left the page without airports). A Recent "Arlanda Airport (ARN)"
  /// hid the same Google row and went straight to the categories.
  Future<void> _pick(
    String address, {
    GeoPoint? point,
    String? title,
    String subtitle = '',
  }) async {
    if (_finishing || _picking) return;
    // OWNER FINAL AIRPORT FLOW (2026-12-15): only the DESTINATION field opens
    // the airport screen here; an airport pickup (or stop) is taken as is,
    // and its terminal is chosen on Set pickup.
    if (_active != 'destination') return _choose(address, point: point);
    // Fable 2026-12-15: a second tap while the airport is looked up opened
    // a second airport screen; one tap at a time.
    _picking = true;
    try {
      final airport = await _airportOf(
        title ?? _split(compactAddress(address)).$1,
        title == null ? address : subtitle,
        point,
      );
      if (!mounted) return;
      if (airport != null) {
        await _openAirport(airport, fallback: address);
      } else {
        await _choose(address, point: point);
      }
    } finally {
      _picking = false;
    }
  }

  /// A tap is being looked up (airport list, its points, the map pick).
  bool _picking = false;

  Future<AirportPickup?> _airportOf(
    String title,
    String subtitle,
    GeoPoint? point,
  ) async {
    // A terminal already picked is the place itself.
    if (point != null &&
        AirportPlaceMemory.pointIdAt(point.latitude, point.longitude) != null) {
      return null;
    }
    var list = _airports;
    final repo = _airportRepo;
    // Read again only for a place that can be an airport (a point to check,
    // or an airport word): an ordinary tap never waits on the network.
    final maybe = point != null || namesAnAirport('$title $subtitle');
    if (list.isEmpty && repo != null && maybe) {
      list = await repo.enabled();
      if (mounted && list.isNotEmpty) setState(() => _airports = list);
    }
    return airportOfResult(list, title, subtitle, point);
  }

  /// AIRPORT-TERMINAL (owner 2026-12-14): an airport result opens the
  /// airport screen; its chosen terminal point becomes the place. When the
  /// airport's points cannot be read, the place is taken as tapped
  /// ([fallback]) rather than nothing happening.
  Future<void> _openAirport(AirportPickup summary, {String? fallback}) async {
    final repo = _airportRepo;
    final airport = repo == null ? null : await repo.airport(summary.airportId);
    if (!mounted) return;
    if (airport == null) {
      if (fallback != null) await _choose(fallback);
      return;
    }
    // Fable item 5: with [RoutePickerPage.onReady] the airport screen stays
    // (busy) after Confirm until the next screen covers it, so this
    // screen never shows again in between.
    final handed = Completer<AirportPoint?>();
    final route = MaterialPageRoute<AirportPoint>(
      builder: (_) => AirportTerminalPage(
        airport: airport,
        onConfirm: widget.onReady == null
            ? null
            : (p) {
                if (!handed.isCompleted) handed.complete(p);
              },
      ),
    );
    _airportRoute = route;
    unawaited(
      Navigator.of(context).push<AirportPoint>(route).then((p) {
        if (!handed.isCompleted) handed.complete(p);
      }),
    );
    final point = await handed.future;
    if (point == null || !mounted) {
      if (identical(_airportRoute, route)) _airportRoute = null;
      return;
    }
    await _choose(
      '${airport.labelOf(point)}, ${airport.name}',
      point: point.at,
    );
    // Not handed on (the route was not finished): it closes, as before.
    if (!_finishing) _dropAirportRoute();
  }

  /// The airport screen left open over this one (Fable item 5).
  Route<AirportPoint>? _airportRoute;

  void _dropAirportRoute() {
    final route = _airportRoute;
    _airportRoute = null;
    if (route == null || !route.isActive || !mounted) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  void _addStop() {
    if (_stops.length >= _maxStops) return;
    final controller = TextEditingController();
    final focus = FocusNode();
    setState(() {
      _stops.add(controller);
      _stopFocus.add(focus);
      _stopPoints.add(null);
    });
    _activate('stop', stop: _stops.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
  }

  /// Sentry MOVERA-RIDER-4 (fatal, build +97): two quick taps on a stop's
  /// x reached this twice before the rows were built again, with the old
  /// index: `removeAt` threw a RangeError, or took the next stop. The x
  /// now names its stop by its controller ([index] is looked up again from
  /// it), a stop already gone is skipped, the lists change in a
  /// [setState], and the stop's controller and focus are disposed after
  /// the frame that drops its row.
  void _removeStop(int index) {
    if (index < 0 ||
        index >= _stops.length ||
        index >= _stopFocus.length ||
        index >= _stopPoints.length) {
      return;
    }
    final controller = _stops[index];
    final focus = _stopFocus[index];
    setState(() {
      _stops.removeAt(index);
      _stopFocus.removeAt(index);
      _stopPoints.removeAt(index);
      _fullAddress.remove(controller);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.dispose();
      focus.dispose();
    });
    _activate('destination');
    _destinationFocus.requestFocus();
  }

  Future<void> _choose(String address, {GeoPoint? point}) async {
    if (_finishing) return;
    if (_active == 'pickup') {
      setState(() {
        _show(_pickup, address);
        _pickupPoint = point;
      });
      unawaited(_loadMaxStops());
      if (_destination.text.trim().isEmpty) {
        _activate('destination');
        _destinationFocus.requestFocus();
        return;
      }
    } else if (_active == 'stop') {
      setState(() {
        _show(_activeController, address);
        if (_activeStop >= 0 && _activeStop < _stops.length) {
          _stopPoints[_activeStop] = point;
        }
      });
      _activate('destination');
      _destinationFocus.requestFocus();
      return;
    } else {
      setState(() {
        _show(_destination, address);
        _destinationPoint = point;
      });
    }
    await _finish();
  }

  Future<void> _finish() async {
    if (!mounted || _finishing || _destination.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _finishing = true);
    final filled = [
      for (var i = 0; i < _stops.length; i++)
        if (_stops[i].text.trim().isNotEmpty) i,
    ];
    Map<String, dynamic>? draft;
    try {
      draft = await widget.onFinish(
        RoutePickerSelection(
          pickup: _expand(_pickup),
          pickupPoint: _pickupPoint,
          destination: _expand(_destination),
          destinationPoint: _destinationPoint,
          stops: [for (final i in filled) _expand(_stops[i])],
          stopPoints: [for (final i in filled) _stopPoints[i]],
        ),
      );
    } catch (_) {
      // UI-02: a failed lookup (offline, timeout) used to leave the picker
      // busy for good, ignoring every later tap. Say so and stay usable.
      if (mounted) _showFinishFailed();
    } finally {
      if (mounted && draft == null) setState(() => _finishing = false);
    }
    if (!mounted || draft == null) return;
    final ready = widget.onReady;
    if (ready != null) return ready(draft);
    Navigator.of(context).pop(draft);
  }

  void _showFinishFailed() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('route-picker-finish-failed'),
          content: Text(context.l10n.routeCouldNotReach),
          behavior: SnackBarBehavior.floating,
          // Long enough to read and tap after a 25 s wait on a slow server.
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: context.l10n.tryAgain,
            onPressed: _finish,
          ),
        ),
      );
  }

  /// Enter takes the first row the rider sees: a matching recent place,
  /// else the first suggestion, but only once the list answers what the
  /// field says now (rider-u90).
  void _chooseFirstRow() {
    final recent = _recentMatches();
    if (recent.isNotEmpty) {
      _pick(recent.first);
      return;
    }
    if (_results.isEmpty ||
        _resultsQuery.trim() != _activeController.text.trim()) {
      return;
    }
    final first = _results.first;
    _pick(
      first.address,
      point: first.point,
      title: first.title,
      subtitle: first.subtitle,
    );
  }

  Future<void> _pickOnMap() async {
    if (_picking) return;
    _picking = true;
    try {
      await _pickOnMapNow();
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickOnMapNow() async {
    final pickup = _active == 'pickup';
    // rider-u89: the field shows the short, translated label; the caller
    // compares the address with the one it stored (English, in full) to
    // tell what the rider typed, so it gets that one back.
    final result = await widget.onPickOnMap(
      pickup: pickup,
      address: _expand(_activeController),
    );
    if (result == null || !mounted) return;
    // AIRPORT-TERMINAL: a point set at an enabled airport opens the airport
    // screen; its terminal point replaces the pin.
    final at = result.point;
    // OWNER FINAL AIRPORT FLOW: the destination only (pickup: Set pickup).
    final airport = _active != 'destination'
        ? null
        : await _airportRepo?.at(at.latitude, at.longitude);
    if (!mounted) return;
    if (airport != null) {
      final near = airport.nearest(at);
      final point = await Navigator.of(context).push<AirportPoint>(
        MaterialPageRoute(
          builder: (_) => AirportTerminalPage(
            airport: airport,
            initialPointId: near.pointId,
          ),
        ),
      );
      if (!mounted) return;
      if (point != null) {
        await _choose(
          '${airport.labelOf(point)}, ${airport.name}',
          point: point.at,
        );
        return;
      }
    }
    await _choose(result.address, point: result.point);
  }

  Future<void> _setFavourite(String target) async {
    final saved = await widget.onSetFavourite?.call(target);
    if (!mounted || saved == null || saved.trim().isEmpty) return;
    setState(() {
      if (target == 'home') _home = saved;
      if (target == 'work') _work = saved;
    });
  }

  TextStyle _t(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _ink,
  }) => _tAt(
    math.max(size * _textScale, _textFloor),
    weight: weight,
    color: color,
  );

  /// A size that does not follow the screen scale (header title, button).
  TextStyle _tAt(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _ink,
  }) => moveraFont(fontSize: size, fontWeight: weight, color: color);

  /// Plan your ride step 2 (Fable 2026-12-05): every text on this screen
  /// is 0.8 x its old size, never under 11 pt; the rider's system text
  /// size still multiplies on top.
  static const double _textScale = 0.8;
  static const double _textFloor = 11;

  /// rider-u91: a place the rider named ('Mamma', type 'mamma') shows that
  /// name; a known type keeps its translated label, and a place with no
  /// name of its own reads 'Other'.
  String _savedPlaceTitle(SavedPlaceData place) {
    final label = placeLabelFor(place.type);
    if (label != L10n.current.placeOther) return label;
    final title = place.title.trim();
    // A saved place with no title reads back its raw type key as title.
    return title.isEmpty || title == place.type.trim() ? label : title;
  }

  (String, String) _split(String address) {
    final i = address.indexOf(',');
    if (i < 0) return (address, '');
    return (address.substring(0, i).trim(), address.substring(i + 1).trim());
  }

  List<Widget> _beforeTyping() {
    final rows = <Widget>[];
    final knownPickup = _knownPickup;
    if (_active == 'pickup' && knownPickup != null) {
      rows.add(
        _row(
          icon: Icons.near_me_outlined,
          iconColor: _accent,
          title: Text(
            context.l10n.myLocation,
            style: _t(16, weight: FontWeight.w600, color: _accent),
          ),
          subtitle: compactAddress(knownPickup),
          onTap: () => _choose(knownPickup, point: widget.here),
        ),
      );
    }
    // Step 3: in new booking Home, Work and the saved places are chips
    // (mockup v5), so they are not repeated here. The Set Home / Set Work
    // rows are gone in every caller; the others keep saved ones as rows.
    for (final (target, label, value) in [
      ('home', context.l10n.placeHome, _home),
      ('work', context.l10n.placeWork, _work),
    ]) {
      if (_showChips || value == null || value.trim().isEmpty) continue;
      rows.add(
        _row(
          key: ValueKey('route-picker-saved-$target'),
          leading: AppIconAsset(
            target == 'home' ? AppAssets.solarHome : AppAssets.solarCase,
            size: 24,
            color: _ink,
          ),
          title: Text(label, style: _t(16)),
          subtitle: compactAddress(value),
          onTap: () => _pick(value),
        ),
      );
    }
    for (final place
        in _showChips ? const <SavedPlaceData>[] : widget.savedPlaces) {
      final address = place.address.trim();
      if (address.isEmpty) continue;
      rows.add(
        _row(
          leading: AppIconAsset(
            placeIconAssetFor(place.type),
            size: 24,
            color: _ink,
          ),
          title: Text(_savedPlaceTitle(place), style: _t(16)),
          subtitle: compactAddress(address),
          onTap: () => _pick(address),
        ),
      );
    }
    // A clean list: up to ten real places, no repeats of the same spot.
    final recent = <String>[];
    final seenRecent = <String>{};
    for (final address in widget.recent) {
      final short = compactAddress(address);
      // rider-r5-34: the stored label is English; the short one is not.
      if (short.isEmpty || _isFallbackLabel(address)) continue;
      if (!seenRecent.add(short.toLowerCase())) continue;
      recent.add(address);
      if (recent.length == RoutePickerPage.maxRecentRows) break;
    }
    if (recent.isNotEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 2),
          child: Text(
            context.l10n.recent,
            style: _t(13, weight: FontWeight.w600, color: _muted),
          ),
        ),
      );
      for (var i = 0; i < recent.length; i++) {
        rows.add(
          _recentRow(
            recent[i],
            key: ValueKey('route-picker-recent-$i'),
            last: i == recent.length - 1,
          ),
        );
      }
    }
    return rows;
  }

  static bool _isFallbackLabel(String address) =>
      address.trim() == pickupLocationFallbackLabel;

  List<String> _recentMatches() => widget.recent
      .where((r) => !_isFallbackLabel(r) && matchRange(r, _query) != null)
      .take(2)
      .toList();

  /// rider-u92: a suggestion repeats a recent only when it is the same
  /// place: the whole address, or the title against the recent's first
  /// part. 'Kungsgatan 4' is not 'Kungsgatan 44'.
  bool _sameAsRecent(PlaceSuggestion suggestion, String recent) {
    String norm(String value) =>
        foldForSearch(value).replaceAll(RegExp(r'\s+'), ' ').trim();
    final (head, _) = _split(compactAddress(recent));
    return norm(recent) == norm(suggestion.address) ||
        norm(head) == norm(suggestion.title);
  }

  List<Widget> _whileTyping() {
    final recentMatches = _recentMatches();
    final shown = _showAll ? _results : _results.take(4).toList();
    final rows = <Widget>[
      for (final address in recentMatches) _recentRow(address, typed: true),
      for (final (i, s) in shown.indexed)
        if (!recentMatches.any((r) => _sameAsRecent(s, r)))
          _suggestionRow(i, s),
    ];
    if (_results.length > shown.length) {
      rows.add(
        _row(
          icon: Icons.search_rounded,
          iconColor: _ink,
          title: Text(context.l10n.showMoreResults, style: _t(16)),
          onTap: () => setState(() => _showAll = true),
          last: true,
        ),
      );
    }
    if (rows.isEmpty && _searching) {
      rows.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: _accent,
              ),
            ),
          ),
        ),
      );
    } else if (rows.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(
            children: [
              // rider-u82: a failed lookup is a connection problem, not
              // an address that does not exist.
              Text(
                _lookupFailed
                    ? context.l10n.apiUnreachable
                    : context.l10n.noAddressFound,
                textAlign: TextAlign.center,
                style: _t(16, weight: FontWeight.w600),
              ),
              if (!_lookupFailed) ...[
                const SizedBox(height: 4),
                Text(
                  context.l10n.noAddressFoundBody,
                  textAlign: TextAlign.center,
                  style: _t(13.5, weight: FontWeight.w400, color: _muted),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickOnMap,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(context.l10n.tryTheMap),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accent,
                  side: const BorderSide(color: _accent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return rows;
  }

  /// Owner 2026-11-17: the route header slides down from above the top.
  Widget _splitHeader(WhereToSplit? split, Widget header) {
    if (split == null) return header;
    final box = ColoredBox(color: Colors.white, child: header);
    return AnimatedBuilder(
      animation: split.animation,
      builder: (context, child) => FractionalTranslation(
        key: const ValueKey('where-to-split-header'),
        translation: Offset(0, split.headerOffset),
        child: child,
      ),
      child: box,
    );
  }

  /// Owner 2026-11-17: the Home panel (Where to? bar + places) rises from
  /// where it was to meet the header, its bar fading out; X reverses it.
  Widget _splitPanel(WhereToSplit? split, Widget list) {
    if (split == null) return list;
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = MediaQuery.sizeOf(context).height;
        // The list runs to the bottom of the screen, so its open top is
        // the screen height less its own height.
        final listTop = screen - constraints.maxHeight;
        return AnimatedBuilder(
          animation: split.animation,
          builder: (context, child) {
            final shift = split.panelShift(screen, listTop);
            final bar = split.barOpacity;
            final barH = ResSize.h * 58;
            return Transform.translate(
              key: const ValueKey('where-to-split-panel'),
              offset: Offset(0, shift),
              // Above Home's bar the panel is see-through at first, so
              // Home's own handle and offer stay where they are; that strip
              // closes as the bar fades.
              child: Stack(
                children: [
                  Positioned.fill(
                    top: split.barInset * bar,
                    child: const ColoredBox(color: Colors.white),
                  ),
                  Padding(
                    padding: EdgeInsets.only(
                      top: (split.barInset + barH) * bar,
                    ),
                    child: child,
                  ),
                  if (bar > 0)
                    Positioned(
                      left: HomeSheetLayout.sideMargin,
                      right: HomeSheetLayout.sideMargin,
                      top: (split.barInset + barH) * bar - barH,
                      child: IgnorePointer(
                        child: Opacity(
                          key: const ValueKey('where-to-split-bar'),
                          opacity: bar,
                          child: WhereToCard(
                            destinationAddress: null,
                            onDestinationTap: () {},
                            onOpenSchedule: () {},
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
          child: list,
        );
      },
    );
  }

  /// Audit N2: "driver on the way" only once a driver accepted.
  Widget _lockNote(Widget icon) => widget.driverOnTheWay
      ? Tooltip(message: context.l10n.routeDriverOnTheWay, child: icon)
      : icon;

  /// The list a large text header always leaves under itself.
  static const double _listKeeps = 120;

  @override
  Widget build(BuildContext context) {
    final typing = _query.trim().isNotEmpty;
    final split = WhereToSplit.maybeOf(context);
    final media = MediaQuery.of(context);
    final Widget header = _splitHeader(
      split,
      // Large text (L-RIDER-LARGE-TEXT-20): with the keyboard up the header
      // never takes more than the room less 120 pt for the list, and
      // scrolls inside. What fits is unchanged.
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.max(
            0.0,
            media.size.height -
                media.viewInsets.bottom -
                media.padding.top -
                _listKeeps,
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (split != null)
                SizedBox(height: MediaQuery.paddingOf(context).top),
              // Swipe down on the header to close, like a sheet.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) > 300) {
                    Navigator.of(context).maybePop();
                  }
                },
                child: SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      IconButton(
                        constraints: _tapTarget,
                        tooltip: context.l10n.close,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: _ink,
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            widget.pageTitle ?? context.l10n.planYourRide,
                            style: _tAt(14.3, weight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 52),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                child: _fields(),
              ),
              // v0.18.9 (G7 decision 5): the zone's max stops, shown
              // once the route has a stop (the server checks it too).
              if (widget.stopsSupported && _stops.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 20, 4),
                  child: Text(
                    _stops.length >= _maxStops
                        ? context.l10n.g7TooManyStops('$_maxStops')
                        : context.l10n.g7MaxStopsShown('$_maxStops'),
                    key: const ValueKey('route-picker-max-stops'),
                    style: _t(12.5, weight: FontWeight.w400, color: _muted),
                  ),
                ),
              if (_showChips && !typing) ?_chipsRow(first: _forMePill()),
            ],
          ),
        ),
      ),
    );
    final Widget panel = Expanded(
      child: _splitPanel(
        split,
        ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + _mapBarSpace()),
          children: typing ? _whileTyping() : _beforeTyping(),
        ),
      ),
    );
    // rider-u88: while the next step runs (geocoding, the time picker, the
    // route-change price) back must not close the picker under it; that
    // step would then open its sheet over the screen the rider went back to.
    return PopScope(
      canPop: !_finishing,
      // Owner 2026-12-04 (grey keyboard, black corners): from the Where to?
      // bar / Later the page was see-through even when open. The Scaffold
      // shrinks its body above the keyboard, so nothing was painted behind
      // the iOS 26 glass keyboard (the opaque route hides Home): black, and
      // the keyboard sampled it as grey. See-through only while it moves.
      child: AnimatedBuilder(
        animation: split?.animation ?? kAlwaysCompleteAnimation,
        builder: (context, child) {
          final open = split == null || split.animation.isCompleted;
          // CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08): no grey layer
          // behind the keyboard any more (no bar on it); white, opaque, so
          // the glass keyboard still samples a light colour. The body
          // ColoredBox is always in the tree so focus and state never reset
          // when the keyboard toggles.
          return Scaffold(
            backgroundColor: open ? Colors.white : Colors.transparent,
            body: ColoredBox(
              key: const ValueKey('route-picker-body-white'),
              color: open ? Colors.white : Colors.transparent,
              child: child,
            ),
          );
        },
        child: SafeArea(
          top: split == null,
          bottom: false,
          child: Stack(
            children: [
              Column(
                // Opening, the header comes last so it paints over the rising
                // panel (owner 2026-11-17: from an UP sheet they overlap
                // briefly); otherwise the usual top-down order.
                verticalDirection: split == null
                    ? VerticalDirection.down
                    : VerticalDirection.up,
                children: split == null ? [header, panel] : [panel, header],
              ),
              if ((widget.finishLabel != null || _rerouted) &&
                  !typing &&
                  _destination.text.trim().isNotEmpty)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: _mapBarSpace() + 16,
                  child: ButtonMinHeight(
                    height: 54,
                    child: FilledButton(
                      key: const ValueKey('route-picker-done'),
                      onPressed: _finishing ? null : _finish,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF11181D),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        widget.finishLabel ?? context.l10n.seePrices,
                        style: _tAt(
                          16,
                          weight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ?_mapBar(),
              if (_finishing)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x33FFFFFF),
                    child: Center(
                      child: CircularProgressIndicator(color: _accent),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

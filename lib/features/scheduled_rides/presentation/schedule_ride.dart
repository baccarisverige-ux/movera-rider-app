import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/features/home/domain/home_zone_city.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:dotted_line/dotted_line.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/features/scheduled_rides/application/scheduled_rides_controller.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/destination_search/domain/place_suggestion.dart';
import 'package:movera_rider/features/destination_search/presentation/address_suggestion_list.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/scheduled_category_gate.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

class ScheduleRide extends StatefulWidget {
  const ScheduleRide({super.key, this.editing});

  final Reservation? editing;

  /// What the Schedule map draws on top of the rider's blue location dot:
  /// nothing. CODE-4: a template marker labelled "Your location" sat at
  /// Stockholm Centralen for every rider.
  static const Set<Marker> mapMarkers = <Marker>{};

  @override
  State<ScheduleRide> createState() => _ScheduleRideState();
}

class _ScheduleRideState extends State<ScheduleRide> {
  static const Color _scheduleInk = RiderLook.ink;
  static const Color _scheduleMuted = RiderPlain.words;
  static const Color _scheduleLine = RiderLook.line;

  /// Same switch as Home's `_stopsSupported`: stops typed here go through
  /// `ScheduledRideSession.stops` → `SelectRide(stops:)`, which quotes them
  /// and books them on the reservation (rider-r4-28).
  static const bool _stopsSupported = true;

  // rider-87: the "Current location" stand-in, in the app language. The
  // ride still records the stand-in itself ([_pickupLabel]).
  final TextEditingController _pickupController = TextEditingController(
    text: L10n.place('Current location'),
  );

  /// The pickup as the booking reads it: the translated stand-in shown in
  /// the field is the "Current location" stand-in.
  String get _pickupLabel {
    final text = _pickupController.text;
    return text.trim() == L10n.current.currentLocation
        ? 'Current location'
        : text;
  }

  final TextEditingController _dropoffController = TextEditingController();
  final List<TextEditingController> _stopControllers = [];

  /// The address field being typed in; its suggestions show under the card.
  TextEditingController? _typing;
  final AddressSuggester _suggester = AddressSuggester();

  /// Suggestions the rider picked, per field (address and point). Dropped
  /// as soon as that field's text changes again.
  final Map<TextEditingController, PlaceSuggestion> _picked = {};

  /// The picked point for [controller], while its text is still the pick.
  LatLng? _pickedPoint(TextEditingController controller) {
    final picked = _picked[controller];
    final point = picked?.point;
    if (picked == null || point == null) return null;
    if (controller.text.trim() != picked.address.trim()) return null;
    return LatLng(point.latitude, point.longitude);
  }

  void _pickSuggestion(PlaceSuggestion suggestion) {
    final controller = _typing;
    if (controller == null) return;
    setState(() {
      controller.text = suggestion.address;
      _picked[controller] = suggestion;
      _typing = null;
    });
    _suggester.clear();
    _syncRouteToSession();
  }

  // ignore: unused_field
  GoogleMapController? _mapController;
  final ScheduledRideSession _session = ScheduledRideSession();

  // Default location
  static const CameraPosition _initialPosition = CameraPosition(
    target: LatLng(59.3293, 18.0686), // neutral map fallback
    zoom: 14.0,
  );
  bool _nextInFlight = false;
  bool _mapParked = false;

  /// The changed ride came without a zone and none was known for its pickup
  /// yet: its booked moment, not a clock time, is taken to the next page.
  bool _zoneUnknown = false;

  /// The pickup zone's time zone from its config, once read (Q9).
  String? _pickupTimeZone;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _pickupController.text = L10n.place(editing.pickup.label);
      _dropoffController.text = editing.destination.label;
      // rider-63: the booked time in its own pickup zone (owner decision
      // 9: a ride with no zone is read on the home zone's clock it is
      // edited in, not as the phone's wall time).
      // None kept: the pickup place's zone, as the next page reads it.
      final place = RiderZones.find(editing.pickup.lat, editing.pickup.lng);
      _zoneUnknown = editing.timeZone == null && place == null;
      final zone = editing.timeZone ?? (place ?? RiderZones.home).timeZone;
      _session.captureSchedule(
        ZoneClock.wallTime(zone, editing.scheduledPickupAt),
        timezone: zone,
      );
      _session.captureRideType(editing.categoryId);
      _session.capturePayment(editing.paymentBrand ?? editing.paymentMethod);
      if (editing.hasPreferences) _session.captureNote(editing.note!.trim());
      // rider-r4-28: the booked stops, so a changed ride keeps them.
      for (final stop in editing.stops.take(3)) {
        _stopControllers.add(
          TextEditingController(text: stop.label)
            ..addListener(_syncRouteToSession),
        );
      }
    }
    setWebOverlayOpen(true);
    _pickupController.addListener(_syncRouteToSession);
    _dropoffController.addListener(_syncRouteToSession);
    _syncRouteToSession();
  }

  @override
  void dispose() {
    _pickupController.removeListener(_syncRouteToSession);
    _dropoffController.removeListener(_syncRouteToSession);
    _pickupController.dispose();
    _dropoffController.dispose();
    for (final controller in _stopControllers) {
      controller.removeListener(_syncRouteToSession);
      controller.dispose();
    }
    sc.dispose();
    _suggester.dispose();
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.schedule);
    super.dispose();
  }

  int currentStep = 0;
  int? _tripMinutes;

  void _syncRouteToSession() {
    _session.captureRoute(
      pickup: _pickupLabel,
      dropoff: _dropoffController.text,
      stops: _stopControllers
          .map((controller) => controller.text.trim())
          .where((value) => value.isNotEmpty)
          .toList(),
    );
  }

  Future<void> goToNextStep() async {
    if (_nextInFlight) return;
    _nextInFlight = true;
    setState(() {});
    try {
      FocusScope.of(context).unfocus();
      _syncRouteToSession();
      if (currentStep == 0) {
        await _confirmPickupThenCalendar();
        return;
      }
      if (currentStep >= 1) {
        var addStopAsked = false;
        await _withParkedScheduleMap(() {
          return openScheduledCategorySelector(
            context,
            session: _session,
            editingReservationId: widget.editing?.reservationId,
            initialRideId: widget.editing?.categoryId,
            initialPaymentMethod:
                widget.editing?.paymentBrand ?? widget.editing?.paymentMethod,
            // Job 7 idea 2: "+" on the categories screen comes back to this
            // route with a new empty stop, focused; the time stays.
            onAddStop: _stopsSupported && _stopControllers.length < 3
                ? () => addStopAsked = true
                : null,
          );
        });
        if (addStopAsked && mounted) {
          setState(() => currentStep = 0);
          _addStop(focus: true);
        }
      }
    } finally {
      _nextInFlight = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _withParkedScheduleMap(Future<void> Function() action) async {
    final parkedNow = !_mapParked;
    if (parkedNow) {
      setState(() => _mapParked = true);
      AppScope.instance.maps.detach(owner: MapOwners.schedule);
      _mapController = null;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    try {
      await action();
    } finally {
      if (parkedNow && mounted) {
        setState(() => _mapParked = false);
      }
    }
  }

  /// Where the pin page opens when the pickup was not found: the last place
  /// the app knows, else the city of the rider's zone (as Home's map).
  Future<LatLng> _defaultStart() async {
    final known =
        StartWarmup.startPoint() ??
        await AppScope.instance.location.readLastGoodFix();
    if (known != null) return LatLng(known.latitude, known.longitude);
    return homeZoneCity(
      await LocationRepository.readLastZone() ?? RiderZones.home,
    );
  }

  Future<void> _confirmPickupThenCalendar() async {
    // Only the camera start for the pin screen: the rider confirms the real
    // spot there (CODE-5). Without a found point it opens on a default one,
    // which Confirm does not take until the pin moved or a fix arrived.
    final label = _pickupLabel;
    final found =
        _pickedPoint(_pickupController) ?? await resolveScheduledPoint(label);
    final start = found ?? await _defaultStart();
    if (!mounted) return;
    final spot = await ConfirmPickupSpot.open(
      context,
      initialPosition: start,
      initialAddress: _pickupLabel.trim().isEmpty
          ? 'Current location'
          : _pickupLabel.trim(),
      confirmLabel: context.l10n.confirmPickupSpot,
      positionIsFallback: found == null,
      // The position may only have been slow; never for a typed address.
      refreshCurrentLocation: found == null && label == 'Current location',
    );
    if (spot == null || !mounted) return;
    // The drop-off must be a real place before choosing a time; its distance
    // gives the honest arrival estimate on the next screen.
    final LatLng? dropoff;
    try {
      // A picked suggestion already has its point; else geocode the text.
      dropoff =
          _pickedPoint(_dropoffController) ??
          await findScheduledPoint(_dropoffController.text);
    } on ScheduledPointLookupFailed {
      // rider-r5-23: the lookup failed; the address may be fine.
      if (mounted) MoveraToast.show(context, context.l10n.apiUnreachable);
      return;
    }
    if (!mounted) return;
    if (dropoff == null) {
      MoveraToast.show(context, context.l10n.resValidDestination);
      return;
    }
    // Review round 3: no client trip-time guess (the server quote gives it).
    _tripMinutes = null;
    _pickupController.text = L10n.place(spot.address);
    _session.capturePickupPoint(
      spot.position.latitude,
      spot.position.longitude,
      address: spot.address,
    );
    _syncRouteToSession();
    // Q9: the pickup zone's time zone, as its config names it.
    final timeZone = await AppScope.instance.riderConfig.timeZoneAt(
      spot.position.latitude,
      spot.position.longitude,
    );
    if (!mounted) return;
    if (widget.editing case final editing? when _zoneUnknown) {
      _zoneUnknown = false;
      _session.captureSchedule(
        ZoneClock.wallTime(timeZone, editing.scheduledPickupAt),
        timezone: timeZone,
      );
    }
    setState(() {
      _pickupTimeZone = timeZone;
      currentStep = 1;
    });
  }

  void goToPreviousStep() {
    FocusScope.of(context).unfocus();
    if (currentStep == 0) {
      Navigator.pop(context);
      return;
    }
    setState(() => currentStep -= 1);
  }

  void _editRoute() {
    FocusScope.of(context).unfocus();
    if (currentStep == 0) return;
    setState(() => currentStep = 0);
  }

  /// The stop field opened by "+" on the categories screen (keyboard up).
  TextEditingController? _autofocusStop;

  void _addStop({bool focus = false}) {
    if (!_stopsSupported || _stopControllers.length >= 3) return;
    final controller = TextEditingController();
    controller.addListener(_syncRouteToSession);
    setState(() {
      _stopControllers.add(controller);
      if (focus) _autofocusStop = controller;
    });
    _syncRouteToSession();
  }

  void _removeStop(int index) {
    final controller = _stopControllers.removeAt(index);
    if (_typing == controller) {
      _typing = null;
      _suggester.clear();
    }
    _picked.remove(controller);
    controller.removeListener(_syncRouteToSession);
    controller.dispose();
    setState(() {});
    _syncRouteToSession();
  }

  ScrollController sc = ScrollController();

  Widget _buildPanelContent() {
    if (currentStep == 0) {
      return _buildAddressStep();
    }
    return ScheduleDateTimeSelector(
      onConfirm: goToNextStep,
      onBack: goToPreviousStep,
      body: body(),
      session: _session,
      tripMinutes: _tripMinutes,
      // Q9: the pickup zone's local time.
      timeZone:
          _pickupTimeZone ??
          PickupSchedule.at(_session.pickupLat, _session.pickupLng).timeZone,
      // rider-r4-10: the zone's reservation horizon.
      horizonDays: PickupSchedule.at(
        _session.pickupLat,
        _session.pickupLng,
      ).horizonDays,
    );
  }

  Widget _buildAddressStep() {
    final canContinue = _dropoffController.text.trim().isNotEmpty;
    return RiderBlueTop(
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Material(
                            color: RiderLook.softButton,
                            shape: const CircleBorder(),
                            child: InkWell(
                              onTap: goToPreviousStep,
                              customBorder: const CircleBorder(),
                              // rider-u167: the button has a name.
                              child: Semantics(
                                button: true,
                                label: context.l10n.back,
                                child: const SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Icon(
                                    Icons.arrow_back_rounded,
                                    size: 23,
                                    color: _scheduleInk,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            // rider-90: in the app language.
                            context.l10n.scheduleHeaderCaps,
                            style: moveraFont(
                              color: _scheduleMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      Text(
                        context.l10n.planYourRide,
                        style: moveraFont(
                          color: _scheduleInk,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        context.l10n.schedWherePickup,
                        style: moveraFont(
                          color: _scheduleMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 25),
                      Container(
                        padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
                        decoration: BoxDecoration(
                          color: RiderLook.card,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          children: [
                            _scheduleAddressField(
                              controller: _pickupController,
                              label: context.l10n.pickup,
                              hint: context.l10n.schedEnterPickup,
                              mark: RiderRouteMark.pickup,
                            ),
                            const Divider(
                              height: 1,
                              indent: 42,
                              color: RiderLook.cardLine,
                            ),
                            if (_stopsSupported)
                              for (
                                var index = 0;
                                index < _stopControllers.length;
                                index++
                              ) ...[
                                _scheduleAddressField(
                                  controller: _stopControllers[index],
                                  label: context.l10n.stopNumber(
                                    '${index + 1}',
                                  ),
                                  hint: context.l10n.schedEnterStop,
                                  mark: RiderRouteMark.stop,
                                  onRemove: () => _removeStop(index),
                                ),
                                const Divider(
                                  height: 1,
                                  indent: 42,
                                  color: RiderLook.cardLine,
                                ),
                              ],
                            _scheduleAddressField(
                              controller: _dropoffController,
                              label: context.l10n.schedDropoff,
                              hint: context.l10n.whereTo,
                              mark: RiderRouteMark.dropoff,
                            ),
                          ],
                        ),
                      ),
                      if (_typing != null)
                        AddressSuggestionList(
                          suggester: _suggester,
                          onPick: _pickSuggestion,
                        ),
                      const SizedBox(height: 13),
                      if (_stopsSupported && _stopControllers.length < 3)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _addStop,
                            style: TextButton.styleFrom(
                              foregroundColor: _scheduleInk,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: Text(
                              context.l10n.addAStop,
                              style: moveraFont(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 25),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: RiderLook.card,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            RiderSmallDrawing(
                              RiderSticker.clock.asset,
                              size: 28,
                              room: 21,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                context.l10n.schedDateNext,
                                style: moveraFont(
                                  color: RiderPlain.strong,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: _scheduleLine)),
                ),
                child: SafeArea(
                  top: false,
                  child: PointerInterceptor(
                    child: ButtonMinHeight(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: canContinue && !_nextInFlight
                            ? goToNextStep
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _scheduleInk,
                          disabledBackgroundColor: RiderPlain.off,
                          foregroundColor: Colors.white,
                          disabledForegroundColor: RiderPlain.offWords,
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          context.l10n.next,
                          style: moveraFont(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scheduleAddressField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required RiderRouteMark mark,
    VoidCallback? onRemove,
  }) {
    return Row(
      children: [
        SizedBox(width: 38, child: Center(child: mark.mark)),
        Expanded(
          child: TextField(
            autofocus: identical(controller, _autofocusStop),
            keyboardAppearance: MoveraKeyboard.appearance,
            autocorrect: MoveraKeyboard.autocorrect,
            enableSuggestions: MoveraKeyboard.enableSuggestions,
            controller: controller,
            onChanged: (value) {
              setState(() {
                _typing = controller;
                _picked.remove(controller);
              });
              _suggester.type(value);
            },
            textInputAction: MoveraKeyboard.action,
            // Owner 2026-12-04 (done key everywhere): done on the pickup still
            // moves on to the drop-off without closing the keyboard, as the
            // old next key did.
            onEditingComplete: controller == _dropoffController
                ? null
                : () => FocusScope.of(context).nextFocus(),
            style: moveraFont(
              color: _scheduleInk,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              labelStyle: moveraFont(
                color: _scheduleMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
              hintStyle: moveraFont(
                color: _scheduleMuted.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
        if (onRemove != null)
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
            color: _scheduleMuted,
            iconSize: 18,
            tooltip: context.l10n.removeStop,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goToPreviousStep();
      },
      child: PointerInterceptor(child: Scaffold(body: _buildPanelContent())),
    );
  }

  Widget verticleCircle({
    String? icon,
    bool isStop = false,
    String? stopText,
    bool removeDottedLine = false,
  }) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: ResSize.h * 32,
            width: ResSize.w * 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColor.liteBlue,
            ),
            child: Center(
              child: isStop
                  ? TextWidget(
                      text: stopText,
                      fontWeight: fwBold,
                      fontSize: 16,
                      color: AppColor.black,
                    )
                  : Image.asset(icon!, height: ResSize.h * 22),
            ),
          ),
          removeDottedLine
              ? 0.height
              : Expanded(
                  child: DottedLine(
                    dashLength: 3,
                    dashGapLength: 3,
                    lineThickness: 1.4,
                    dashColor: AppColor.black,
                    direction: Axis.vertical,
                  ),
                ),
        ],
      ),
    );
  }

  Widget horizentalLocation({String? title, location, bool isStop = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextWidget(
          fontSize: 12,
          fontWeight: fwSemiBold,
          text: title,
          color: Color(0xffA3A3A3),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                location!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: moveraFont(
                  fontSize: 15,
                  fontWeight: fwSemiBold,
                  color: AppColor.black,
                ),
              ),
            ),
            isStop
                ? Row(
                    children: [
                      10.width,
                      Image.asset(AppAssets.removeStop, height: ResSize.h * 24),
                    ],
                  )
                : SizedBox(),
          ],
        ),
      ],
    );
  }

  Widget body() {
    return SizedBox(
      child: Stack(
        children: [
          _mapParked
              ? const ColoredBox(color: Color(0xFFF5F6F6))
              : CustomGoogleMap(
                  initialPosition: _initialPosition,
                  markers: ScheduleRide.mapMarkers,
                  myLocationEnabled: true,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  compassEnabled: false,
                  buildingsEnabled: true,
                  indoorViewEnabled: false,
                  mapType: MapType.normal,
                  onMapCreated: (GoogleMapController controller) {
                    _mapController = controller;
                    AppScope.instance.maps.attach(
                      controller,
                      owner: MapOwners.schedule,
                    );
                  },
                  onTap: (LatLng position) {
                    // Handle map tap events
                  },
                ),
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: screenHorizPadding),
              child: Column(
                children: [
                  50.height,
                  Row(
                    children: [
                      InkWell(
                        onTap: goToPreviousStep,
                        child: Container(
                          height: ResSize.h * 24,
                          width: ResSize.w * 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColor.white,
                            boxShadow: [
                              BoxShadow(
                                offset: const Offset(0, 4),
                                color: Color(
                                  0xff606060,
                                  // ignore: deprecated_member_use
                                ).withValues(alpha: 0.12),
                                spreadRadius: 6,
                                blurRadius: 40,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              Icons.arrow_back_ios_rounded,
                              color: AppColor.black,
                              size: ResSize.h * 18,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  18.height,
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: AppColor.white,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: ResSize.w * 16,
                        vertical: ResSize.h * 16,
                      ),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height:
                                    ResSize.h * 230, // more height to fit A & B
                                child: Column(
                                  children: [
                                    5.height,
                                    // Pickup Circle
                                    verticleCircle(icon: AppAssets.gps),

                                    2.height,
                                    verticleCircle(isStop: true, stopText: "A"),
                                    2.height,
                                    verticleCircle(isStop: true, stopText: "B"),
                                    2.height,
                                    verticleCircle(
                                      icon: AppAssets.location,
                                      removeDottedLine: true,
                                    ),
                                  ],
                                ),
                              ),
                              12.width,
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GestureDetector(
                                      onTap: _editRoute,
                                      child: horizentalLocation(
                                        title: context.l10n.pickup,
                                        location: _session.pickup,
                                      ),
                                    ),
                                    9.height,
                                    Divider(
                                      height: 0,
                                      thickness: 0.2,
                                      color: AppColor.border,
                                    ),
                                    9.height,

                                    horizentalLocation(
                                      title: context.l10n.stopNumber('1'),
                                      isStop: true,
                                      location: _session.stops.isNotEmpty
                                          ? _session.stops[0]
                                          : context.l10n.notAdded,
                                    ),
                                    9.height,
                                    Divider(
                                      height: 0,
                                      thickness: 0.2,
                                      color: AppColor.border,
                                    ),
                                    9.height,

                                    horizentalLocation(
                                      isStop: true,
                                      title: context.l10n.stopNumber('2'),
                                      location: _session.stops.length > 1
                                          ? _session.stops[1]
                                          : context.l10n.notAdded,
                                    ),
                                    9.height,
                                    Divider(
                                      height: 0,
                                      thickness: 0.2,
                                      color: AppColor.border,
                                    ),
                                    9.height,

                                    horizentalLocation(
                                      title: context.l10n.schedDropoff,
                                      location: _session.dropoff,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

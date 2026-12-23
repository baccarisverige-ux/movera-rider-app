// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: the map layer and the parked map.
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideMapLayer on _SelectRideState {
  /// The map under the sheet (moved from build()).
  Widget _mapLayer(double minSheet, bool mapMounted) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      bottom: minSheet,
      // CHOOSE-RIDE-REDESIGN R-5: what the pins say (the top bar's lines
      // too), from the selected row's time.
      child: SelectRideRouteLabelsScope(
        labels: _r5.labels,
        child: AnimatedBuilder(
          animation: _r5.mapPlace,
          builder: (context, map) => Transform.translate(
            offset: Offset(0, -_mapBoxLift(MediaQuery.of(context))),
            child: map,
          ),
          child: RepaintBoundary(
            child: mapMounted
                // The nearby cars redraw only the map while they glide.
                ? ParkableMap(
                    parked: _mapParked,
                    placeholder: const SelectRideRouteCanvas(),
                    onResumed: _onKeptMapResumed,
                    child: ValueListenableBuilder<int>(
                      valueListenable: _carTick,
                      builder: (context, _, _) {
                        // The pins and the line are made on a car tick, never by a slide:
                        // the cars do not redraw under the finger.
                        final markers = {
                          // Owner round 2: the free cars around, under
                          // the route's pins.
                          ..._nearbyCarMarkers(),
                          if ((_pickupTimePin ?? _pickupPin) != null)
                            Marker(
                              markerId: const MarkerId('pickup'),
                              position: _pickupPosition,
                              icon: (_pickupTimePin ?? _pickupPin)!,
                              anchor: _pickupTimePin != null
                                  ? RouteTimeMarker.anchor
                                  : const Offset(0.5, 0.5),
                              zIndexInt: 2,
                            ),
                          if ((_destinationTimePin ?? _destinationPin) != null)
                            Marker(
                              markerId: const MarkerId('destination'),
                              position: widget.destinationPosition,
                              icon: (_destinationTimePin ?? _destinationPin)!,
                              anchor: _destinationTimePin != null
                                  ? RouteTimeMarker.anchor
                                  : const Offset(0.5, 0.5),
                              zIndexInt: 2,
                            ),
                          // UI-08: the stops are on the map while booking.
                          ...routeStopMarkers(_locatedStops),
                        };
                        final lines = styledRoute(
                          _roadRoutePoints != null
                              ? resolvedRoutePolyline(
                                  id: 'route',
                                  points: _roadRoutePoints!,
                                  color: RiderRouteStyle.color,
                                )
                              // route-eta-2026-12-01 (owner: never a
                              // straight line): no road line yet = no line.
                              : resolvedRoutePolyline(
                                  id: 'route',
                                  points: const <LatLng>[],
                                  color: RiderRouteStyle.color,
                                ),
                          // CHOOSE-RIDE-REDESIGN R-5: the line ends in this
                          // screen's own colour.
                          colorAt: RiderRouteStyle.chooseRideAt,
                        );
                        return AnimatedBuilder(
                          // Plan job 11: only the logo's padding follows the sheet.
                          animation: _r5.mapPlace,
                          builder: (context, _) => CustomGoogleMap(
                            padding: _mapLogoPadding(MediaQuery.of(context)),
                            // The framing sums use the whole box in every frame.
                            framePadding: EdgeInsets.zero,
                            key: const ValueKey('select-ride-map'),
                            // Owner, live test 2026-10-26 (N6): the booking and trip maps stay
                            // flat; the route is read from above, never along a tilted horizon.
                            tiltWithZoom: false,
                            initialPosition: CameraPosition(
                              target: _pickupPosition,
                              zoom: 13.2,
                            ),
                            markers: markers,
                            polylines: lines,
                            myLocationEnabled: false,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            mapToolbarEnabled: false,
                            compassEnabled: false,
                            buildingsEnabled: false,
                            indoorViewEnabled: false,
                            tiltGesturesEnabled: false,
                            rotateGesturesEnabled: false,
                            onMapCreated: (controller) {
                              final nextMapReadyWatch = _nextMapReadyWatch;
                              if (nextMapReadyWatch != null) {
                                nextMapReadyWatch.stop();
                                RouteTransitionMetrics.nextMapReady(
                                  nextMapReadyWatch.elapsed,
                                );
                                _nextMapReadyWatch = null;
                              }
                              _mapController = controller;
                              AppScope.instance.maps.attach(
                                controller,
                                owner: MapOwners.selectRide,
                              );
                              AppScope.instance.map.drawRoute(
                                'select',
                                GeoPoint(
                                  _pickupPosition.latitude,
                                  _pickupPosition.longitude,
                                ),
                                GeoPoint(
                                  widget.destinationPosition.latitude,
                                  widget.destinationPosition.longitude,
                                ),
                              );
                              AppScope.instance.map.upsertMarker(
                                'pickup',
                                GeoPoint(
                                  _pickupPosition.latitude,
                                  _pickupPosition.longitude,
                                ),
                              );
                              AppScope.instance.map.upsertMarker(
                                'destination',
                                GeoPoint(
                                  widget.destinationPosition.latitude,
                                  widget.destinationPosition.longitude,
                                ),
                              );
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  unawaited(_fitRoute(force: true));
                                }
                              });
                            },
                          ),
                        );
                      },
                    ),
                  )
                : const SelectRideRouteCanvas(),
          ),
        ),
      ),
    );
  }

  /// G25: the map kept under the next stage (native) is this screen's again.
  void _onKeptMapResumed() {
    final controller = _mapController;
    if (controller == null || _mapParked) return;
    AppScope.instance.maps.attach(controller, owner: MapOwners.selectRide);
    _carTick.value++;
    _syncNearbyWatch();
    unawaited(_fitRoute(force: true));
  }

  Future<void> _withParkedMap(Future<void> Function() action) async {
    if (!_mapParked) {
      setState(() => _mapParked = true);
      AppScope.instance.maps.detach(owner: MapOwners.selectRide);
      // G25 step A: on native the map stays mounted (frozen) under the next
      // stage and is attached again on the way back; the web disposes it.
      if (!ParkableMap.keepsMapWhileParked) _mapController = null;
      // Park the current platform map for one frame before mounting the
      // next ride stage. This prevents overlapping map work without a
      // visible arbitrary 90 ms pause.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    try {
      await action();
    } finally {
      final routeIsCurrent =
          mounted && (ModalRoute.of(context)?.isCurrent ?? false);
      if (routeIsCurrent) setState(() => _mapParked = false);
    }
  }
}

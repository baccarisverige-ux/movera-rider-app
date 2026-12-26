part of 'home.dart';

// Home's position button. Owner 2026-12-26: it is not there while the map
// stands at the rider's place, and comes back only when a FINGER moves the
// map: never for the GPS, the app's own camera moves, the sheet or the
// opening. A tap brings the map back to exactly the opening's zoom and place.

/// A camera this near (screen pixels) to another one shows the same map.
const double _sameMapPx = 4;

extension _HomePositionButton on _HomeState {
  /// Home's own live map; null while another screen's map is on top.
  MapView? get _homeMapView {
    final maps = AppScope.instance.maps;
    final map = maps.activeOwner == MapOwners.home ? maps.controller : null;
    return map == null ? null : mapViewOf(map);
  }

  void _handleMapCameraMove(CameraPosition camera) {
    _lastMapZoom = camera.zoom;
    _lastMapTarget = camera.target;
    _locationCtl.noteCameraMove(bearing: camera.bearing, tilt: camera.tilt);
    if (_paintedPinBucket != null &&
        (_paintedPinBucket != _pinBucket || _beamFollowsBearing)) {
      _updateLocationVisuals();
    }
    _noteFingerMove(camera);
    final user = _currentLatLng;
    if (user == null) return;
    AppScope.instance.camera.followOrFree(
      zoom: camera.zoom,
      cameraTarget: GeoPoint(camera.target.latitude, camera.target.longitude),
      user: GeoPoint(user.latitude, user.longitude),
    );
  }

  void _noteFingerMove(CameraPosition camera) {
    if (_showRecenterButton || !mounted) return;
    final rest = _restCamera ??= camera;
    if (cameraGapPx(rest, camera) <= _sameMapPx) return;
    if (_homeMapView?.movedByFinger ?? false) {
      // ignore: invalid_use_of_protected_member
      setState(() => _showRecenterButton = true);
    } else {
      _restCamera = camera;
    }
  }

  /// The map stands on [place] at the opening's zoom: the button goes.
  /// A glide a finger cut short, or that was refused, leaves it there.
  void _hideButtonAt(LatLng place) {
    final pose = _homeMapView?.pose;
    if (!mounted || pose == null) return;
    final goal = CameraPosition(
      target: place,
      zoom: homeOpeningZoom,
      tilt: pose.tilt,
    );
    if (cameraGapPx(pose, goal) > _sameMapPx) return;
    _restCamera = pose;
    if (!_showRecenterButton) return;
    // ignore: invalid_use_of_protected_member
    setState(() => _showRecenterButton = false);
  }

  /// The app itself puts the map on [place] at once (no flight).
  Future<void> _placeMapOn(LatLng place) async {
    await AppScope.instance.maps.moveCamera(
      GeoPoint(place.latitude, place.longitude),
      zoom: homeOpeningZoom,
    );
    _hideButtonAt(place);
  }

  Future<void> _glideAndHide(LatLng place, {required bool follow}) async {
    await _flyToUser(place, follow: follow);
    _hideButtonAt(place);
  }

  Future<void> _recenterOnUser() async {
    unawaited(_startHeadingTracking(fromTap: true));
    AppScope.instance.maps.mode = CameraMode.followUser;
    final known = _currentLatLng;
    // Like the driver app: the camera leaves at once, a smooth glide to the
    // position the live stream already has. It used to wait for a fresh
    // high-accuracy fix first (up to latestFixTimeout, 9 s) before moving.
    final flight = known == null ? null : _glideAndHide(known, follow: false);
    LatLng? fresh;
    try {
      fresh = await _locationCtl.latestFix();
      if (fresh != null && mounted) {
        _currentLatLng = fresh;
        _locationHeading = _locationCtl.heading;
        _updateLocationVisuals();
      }
    } catch (_) {
      // No fresh fix: the glide to the known position stands.
    }
    if (!mounted) return;
    if (fresh != null &&
        (known == null ||
            AppScope.instance.location.distanceBetween(
                  known.latitude,
                  known.longitude,
                  fresh.latitude,
                  fresh.longitude,
                ) >
                _recenterRefineMeters)) {
      // The fresh fix is somewhere else: steer there. Before it the camera
      // had nowhere to go; after the first glide it is only a correction,
      // which leaves a map the rider has taken back by hand alone.
      await _glideAndHide(fresh, follow: known != null);
    } else {
      await flight;
    }
  }

  /// A fresh fix closer than this to the known position does not steer a
  /// running recenter.
  static const double _recenterRefineMeters = 15;

  Widget _positionButton(double sheet) => Positioned(
    right: ResSize.w * 18,
    bottom: _recenterBottom(sheet),
    child: PointerInterceptor(
      child: Tooltip(
        message: context.l10n.homeRecenterMap,
        child: Semantics(
          button: true,
          label: context.l10n.homeRecenterMap,
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 8,
            shadowColor: Colors.black26,
            child: InkWell(
              onTap: _recenterOnUser,
              customBorder: const CircleBorder(),
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.near_me_outlined,
                  color: _HomeState._premiumInk,
                  size: 22,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

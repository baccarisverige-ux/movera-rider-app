import 'dart:async';
import 'dart:math' as math;

import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/config/emergency_numbers.dart';
import 'package:movera_rider/core/realtime/sos_availability.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/presentation/safety_audio_option.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/l10n/l10n.dart';

const Color _ink = RiderLook.ink;
const Color _muted = RiderLook.muted;

class SafetyKitMapButton extends StatelessWidget {
  const SafetyKitMapButton({
    super.key,
    this.rideId,
    this.driverAssigned = true,
    this.fine = false,
  });

  final String? rideId;

  /// G14: false while Movera is still finding a driver (no trip yet).
  final bool driverAssigned;

  /// Owner 2026-12-25 (driver-here-FINAL.png): smaller and finer on the map
  /// of the driver sheet, with the grey shield of that sheet's row.
  final bool fine;

  /// The shield with the check mark, grey where it was blue.
  static const greyShield = 'assets/images/shield_grey.svg';

  /// What a touch reaches around the [fine] button, on every side.
  static const fineEdge = 4.0;

  /// The [fine] button as it is seen: 40, taller with very large text.
  static double fineHeight(TextScaler scaler) =>
      math.max(40, scaler.scale(13.5) * 1.5 + 12);

  @override
  Widget build(BuildContext context) {
    if (fine) return _fine(context);
    return PointerInterceptor(
      child: Material(
        color: Colors.white,
        elevation: 2,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          key: const ValueKey('trip-safety-button'),
          onTap: () => showRideSafetyKit(
            context,
            rideId: rideId,
            driverAssigned: driverAssigned,
          ),
          borderRadius: BorderRadius.circular(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 13.6,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The owner's own shield (2026-12-23, decision 292).
                  const ExcludeSemantics(
                    child: Image(
                      image: AssetImage('assets/images/safety_kit_shield.png'),
                      width: 20,
                      height: 24,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // L-SEARCH-LARGE-CUTS: the pill keeps its one line; a name
                  // too long for it is written just small enough, no "…".
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        context.l10n.safetyKit,
                        maxLines: 1,
                        style: moveraFont(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.15,
                          color: _ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fine(BuildContext context) => PointerInterceptor(
    child: Semantics(
      container: true,
      button: true,
      child: GestureDetector(
        key: const ValueKey('trip-safety-button'),
        behavior: HitTestBehavior.opaque,
        onTap: () => showRideSafetyKit(
          context,
          rideId: rideId,
          driverAssigned: driverAssigned,
        ),
        child: Padding(
          padding: const EdgeInsets.all(fineEdge),
          child: Container(
            height: fineHeight(MediaQuery.textScalerOf(context)),
            padding: const EdgeInsetsDirectional.only(start: 10, end: 15),
            decoration: const ShapeDecoration(
              color: Colors.white,
              shape: StadiumBorder(
                side: BorderSide(color: Color(0x0D1B1D21), width: .5),
              ),
              shadows: [
                BoxShadow(
                  color: Color(0x1F18223A),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.asset(
                  greyShield,
                  width: 24,
                  height: 24,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 6),
                // As above: one line, written small enough, no "…".
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      context.l10n.safetyKit,
                      maxLines: 1,
                      style: moveraFont(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.1,
                        color: _ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SafetyKitSheetRow extends StatelessWidget {
  const SafetyKitSheetRow({
    super.key,
    this.rideId,
    this.driverAssigned = true,
    this.onGrey = false,
  });

  /// It stands in a grey card, so it is white itself.
  final bool onGrey;

  final String? rideId;

  /// G14: false while Movera is still finding a driver (no trip yet).
  final bool driverAssigned;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: onGrey ? Colors.white : RiderLook.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('trip-safety-row'),
        onTap: () => showRideSafetyKit(
          context,
          rideId: rideId,
          driverAssigned: driverAssigned,
        ),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Row(
            children: [
              const RiderStickerInRoom(RiderSticker.shield, room: 22, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.l10n.safetyKit,
                  style: moveraFont(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ),
              const SizedBox.square(
                dimension: 24,
                child: Center(child: RiderChevron()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Contract v0.18.5 `safety.onlyDuringTrip` (owner G14): SOS and Share trip
/// only once a driver has the trip; while Movera is still finding one
/// ([driverAssigned] false) the sheet offers "Call 112" and Safety
/// preferences only (the server answers an SOS then 409 trip_not_live).
Future<void> showRideSafetyKit(
  BuildContext context, {
  String? rideId,
  bool driverAssigned = true,
}) {
  SheetCoordinator.instance.open(RideSheet.safety);
  return MoveraSheet.show<void>(
    context: context,
    builder: (_) => RideSafetyKitSheet(
      rideId: rideId,
      // v0.18.10 (owner G8 Q4): the server's sosAvailable when it said,
      // else a driver has the trip.
      duringTrip:
          (rideId?.trim().isNotEmpty ?? false) &&
          (SosAvailability.forTrip(rideId) ?? driverAssigned),
    ),
  ).whenComplete(() => SheetCoordinator.instance.close(RideSheet.safety));
}

class RideSafetyKitSheet extends StatefulWidget {
  const RideSafetyKitSheet({
    super.key,
    this.rideId,
    this.controller,
    this.duringTrip,
  });
  final String? rideId;
  final SafetyController? controller;

  /// Contract v0.18.5 `safety.onlyDuringTrip` (owner "Only during a trip
  /// (Recommended)"): SOS and Share trip only while a trip is live. Null:
  /// a trip id was given.
  final bool? duringTrip;

  @override
  State<RideSafetyKitSheet> createState() => _RideSafetyKitSheetState();
}

class _RideSafetyKitSheetState extends State<RideSafetyKitSheet> {
  late final SafetyController _ctl =
      widget.controller ?? SafetyController.shared;
  String? _audioNote;
  bool _sosSent = false;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onChange);
    // A Ride check now opens as its own card on the trip screen
    // (RideCheckLayer), so the kit no longer lists pending checks.
    // After this build: load() tells its listeners at once, and the trip
    // screen under the kit is one of them.
    scheduleMicrotask(_ctl.load);
  }

  @override
  void dispose() {
    _ctl.removeListener(_onChange);
    // FLOW-6: Stop audio lives only in this sheet, so closing the sheet
    // stops and saves the recording instead of leaving the mic open. When a
    // Ride check card closed the sheet, the card has taken the recording
    // over with its own Stop (rider-u212/u214).
    if (!_ctl.audio.handedOver) {
      unawaited(_ctl.audio.stopIfRecording(reason: 'sheet_closed'));
    }
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {
      // rider-u199: the OS interrupted the recording and it was saved.
      if (!_ctl.audio.isRecording &&
          _audioNote == context.l10n.safetyKitRecording) {
        _audioNote = context.l10n.recordingSavedLocal;
      }
    });
  }

  TextStyle _text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = _ink,
  }) {
    return moveraFont(fontSize: size, fontWeight: weight, color: color);
  }

  /// The ride screens (Finding, Waiting, On trip) open the kit with their
  /// trip id; without one there is no trip to send an SOS for or share.
  bool get _duringTrip =>
      widget.duringTrip ?? (widget.rideId?.trim().isNotEmpty ?? false);

  /// v0.18.5 `safety.onlyDuringTrip.texts.call112`: with no trip only the
  /// phone's dialer opens; nothing is sent to Movera.
  /// v0.18.57 §79: [number] is a row of the country's emergency numbers.
  Future<void> _dial112([String? number]) async {
    try {
      await _ctl.emergency.callEmergencyNumber(number: number);
    } on EmergencyCallException catch (error) {
      if (mounted) MoveraToast.show(context, error.message);
    }
  }

  /// rider-u215: the SOS reaches Movera whether or not the phone dialer
  /// opens, and the rider is told both results.
  Future<void> _call112() async {
    String? dialError;
    try {
      await _ctl.emergency.callEmergencyNumber();
    } on EmergencyCallException catch (error) {
      dialError = error.message;
    }
    bool? registered;
    try {
      registered = await _ctl.sos(rideId: widget.rideId);
    } catch (_) {
      registered = null;
    }
    if (!mounted) return;
    // v0.18.57 §79: "SOS sent" shows the country's other numbers.
    if (registered == true) setState(() => _sosSent = true);
    final l10n = context.l10n;
    final String message;
    if (dialError != null) {
      message = registered == true ? l10n.sosRegisteredNoDialer : dialError;
    } else {
      message = switch (registered) {
        true => l10n.sosRegistered,
        false => l10n.sosNeedsRide,
        null => l10n.sosNotRegistered,
      };
    }
    MoveraToast.show(context, message);
  }

  Future<void> _toggleAudio() async {
    try {
      if (_ctl.audio.isRecording) {
        await _ctl.audio.stop();
        if (!mounted) return;
        setState(() => _audioNote = context.l10n.recordingSavedLocal);
      } else {
        await _ctl.audio.start(rideId: widget.rideId ?? 'ride_local');
        if (!mounted) return;
        setState(() => _audioNote = context.l10n.safetyKitRecording);
      }
    } on SafetyAudioException catch (error) {
      if (!mounted) return;
      setState(() => _audioNote = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _audioNote = context.l10n.recordingFailed);
    }
  }

  /// Share my trip: the Safety sheet's "Share trip" opens the one Share
  /// trip sheet; the phone's Trip share setting no longer gates it.
  Future<void> _shareTrip() async {
    final nav = Navigator.of(context);
    final ctl = _ctl;
    final rideId = widget.rideId;
    await popCurrentRouteAndWaitForExit(context);
    if (!nav.mounted) return;
    await showShareTripSheet(nav.context, rideId: rideId, controller: ctl);
  }

  Future<void> _openHub() async {
    final nav = Navigator.of(context);
    await popCurrentRouteAndWaitForExit(context);
    if (!nav.mounted) return;
    await nav.push(RightToLeftTransition(SafetyHub(controller: _ctl)));
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    final recording = _ctl.audio.isRecording;
    // Owner decision 10: "Record audio" is hidden for now. A recording that
    // is already running still shows its Stop, so it is never left on.
    final showsAudio = SafetyAudioOption.enabled || recording;
    return PointerInterceptor(
      child: DecoratedBox(
        decoration: riderSheetGround(radius: MoveraTokens.radiusSheet),
        // rider-u216: at large text the sheet scrolls instead of clipping
        // its last rows (Safety preferences).
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + inset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: _ink),
                      tooltip: context.l10n.close,
                    ),
                    Expanded(
                      child: Text(
                        context.l10n.accountSafety,
                        textAlign: TextAlign.center,
                        style: _text(17, weight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.safetyTools,
                  style: _text(22, weight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                if (!_duringTrip)
                  // v0.18.57 §79: one call button per emergency number of the
                  // country; only the dialer opens, nothing goes to Movera.
                  Column(
                    children: [
                      for (final (i, row) in EmergencyNumbers.current.indexed)
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: _Tool(
                                  key: ValueKey('safety-call-${row.number}'),
                                  sticker: RiderSticker.call,
                                  label: EmergencyNumbers.labelFor(
                                    row,
                                    context.l10n.safetyCall112,
                                  ),
                                  onTap: () => _dial112(row.number),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: _Tool(
                          key: const ValueKey('safety-sos'),
                          sticker: RiderSticker.call,
                          label: EmergencyNumbers.labelFor(
                            EmergencyNumbers.main,
                            context.l10n.contact112,
                          ),
                          onTap: _call112,
                        ),
                      ),
                      if (showsAudio) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Tool(
                            icon: recording
                                ? Icons.stop_circle_outlined
                                : Icons.mic_outlined,
                            label: recording
                                ? context.l10n.stopAudio
                                : context.l10n.recordAudio,
                            onTap: _toggleAudio,
                          ),
                        ),
                      ],
                      // Share my trip: not shown while the zone's switch is
                      // off or after a 403 share_trip_off.
                      if (_ctl.shareTripOn &&
                          !_ctl.shareRefusedFor(widget.rideId ?? '')) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Tool(
                            key: const ValueKey('safety-share-trip'),
                            sticker: RiderSticker.share,
                            label: context.l10n.shareTrip,
                            onTap: _shareTrip,
                          ),
                        ),
                      ],
                    ],
                  ),
                if (_duringTrip && _sosSent)
                  for (final row in EmergencyNumbers.others) ...[
                    const SizedBox(height: 10),
                    _Tool(
                      key: ValueKey('sos-call-${row.number}'),
                      sticker: RiderSticker.call,
                      label: row.callText,
                      onTap: () => _dial112(row.number),
                    ),
                  ],
                if (_audioNote != null) ...[
                  const SizedBox(height: 12),
                  Text(_audioNote!, style: _text(12, color: _muted)),
                ],
                const SizedBox(height: 14),
                Material(
                  color: RiderLook.card,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    onTap: _openHub,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        children: [
                          const RiderStickerInRoom(
                            RiderSticker.shield,
                            room: 22,
                            size: 34,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.safetyPreferences,
                                  style: _text(14, weight: FontWeight.w600),
                                ),
                                Text(
                                  context.l10n.safetyPreferencesBody,
                                  style: _text(12, color: _muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox.square(
                            dimension: 24,
                            child: Center(child: RiderChevron()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    super.key,
    this.icon,
    this.sticker,
    required this.label,
    required this.onTap,
  });

  final IconData? icon;
  final RiderSticker? sticker;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RiderLook.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 19, horizontal: 9),
          child: Column(
            children: [
              if (sticker case final sticker?)
                RiderStickerInRoom(sticker, room: 22, size: 38)
              else
                Icon(icon, color: RiderLook.blueText, size: 26),
              const SizedBox(height: 10),
              Text(
                label,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

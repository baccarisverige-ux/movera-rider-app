import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/application/share_trip_actions.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/phone_e164.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_parts.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Share trip v3 (contract v0.18.185 `contract.json#shareTripV3`; owner
/// 2026-11-29 "black and white, simple and classy, the only colour is the
/// real logos").
const Color _ink = ShareTripInk.ink;
const Color _inkSoft = ShareTripInk.soft;

/// Owner 2026-11-29 (v3, Rule 21): "Dela med…" (the phone's share menu) is
/// NOT SHOWN; its code stays below, kept, not removed. The SMS send stays.
const bool _showShareWith = false;

/// Share my trip (contract v0.18.116 `contract.json#shareTrip`; owner
/// 2026-11-02 "Build it for real"): the one Share trip sheet of a live
/// trip, opened from the trip screen's share button and from the Safety
/// sheet. Nothing opens while the zone's switch is off. The link ends by
/// itself at drop-off; the sheet then says "ended", not an error.
Future<void> showShareTripSheet(
  BuildContext context, {
  required String? rideId,
  SafetyController? controller,
}) async {
  final safety = controller ?? SafetyController.shared;
  final id = rideId?.trim() ?? '';
  if (!safety.shareTripOn || id.isEmpty) return;
  await MoveraSheet.show<void>(
    context: context,
    builder: (_) => ShareTripSheet(rideId: id, controller: safety),
  );
}

class ShareTripSheet extends StatefulWidget {
  const ShareTripSheet({super.key, required this.rideId, this.controller});

  final String rideId;
  final SafetyController? controller;

  @override
  State<ShareTripSheet> createState() => _ShareTripSheetState();
}

class _ShareTripSheetState extends State<ShareTripSheet> {
  late final SafetyController _ctl =
      widget.controller ?? SafetyController.shared;
  bool _busy = false;
  String? _note;

  /// v0.18.185: the ticked rows (contact ids). Ticked at open: the
  /// trip-share contacts (shareTrips, or ticked on Dela resestatus).
  final Set<String> _ticked = {};
  final Set<String> _seen = {};

  /// The WhatsApp or SMS round in progress (one contact at a time).
  ShareTripRound? _round;

  /// The line under the rows after the last one was sent.
  int? _allSent;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onChange);
    _tickNew();
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstNumber());
    // A link this phone still holds may have ended on the server.
    unawaited(
      _ctl.refreshShare(widget.rideId).catchError((Object error) {
        AppLog.warning('safety.share.refresh_failed', extra: {'e': '$error'});
      }),
    );
  }

  @override
  void dispose() {
    _ctl.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(_tickNew);
  }

  /// The rows the sheet lists: every saved contact that is on.
  List<EmergencyContact> get _rows => [
    for (final contact in _ctl.contacts)
      if (contact.isEnabled) contact,
  ];

  /// A contact seen for the first time is ticked when it is a trip-share
  /// contact (also one the rider just added with shareTrips true).
  void _tickNew() {
    final recipients = _ctl.tripShareRecipients.toSet();
    for (final contact in _rows) {
      if (_seen.add(contact.id) && recipients.contains(contact.id)) {
        _ticked.add(contact.id);
      }
    }
  }

  List<EmergencyContact> get _tickedRows => [
    for (final contact in _rows)
      if (_ticked.contains(contact.id)) contact,
  ];

  bool get _closed =>
      _ctl.shareRefusedFor(widget.rideId) ||
      !_ctl.shareTripOn ||
      _ctl.shareEndedFor(widget.rideId);

  /// With no saved number the add popup opens first (owner 2026-11-29).
  Future<void> _firstNumber() async {
    if (!mounted) return;
    if (!_ctl.hasLoaded) {
      try {
        await _ctl.load();
      } catch (error) {
        AppLog.warning('safety.share.load_failed', extra: {'e': '$error'});
      }
    }
    if (!mounted || _closed || _rows.isNotEmpty) return;
    await _addNumber();
  }

  Future<void> _addNumber() async {
    final phone = await showAddShareNumberDialog(context, _ctl);
    if (!mounted || phone == null) return;
    setState(() {
      _tickNew();
      for (final contact in _rows) {
        if (contact.phoneE164 == phone) _ticked.add(contact.id);
      }
    });
  }

  void _toggle(EmergencyContact contact) {
    if (_round != null) return;
    setState(() {
      _allSent = null;
      if (!_ticked.remove(contact.id)) _ticked.add(contact.id);
    });
  }

  /// "Dela via WhatsApp (N)" / "Skicka SMS (N)": the first ticked contact
  /// now; the next one with "Fortsätt till {name}" when the rider is back.
  Future<void> _startRound({required bool whatsApp}) async {
    final queue = _tickedRows;
    if (queue.isEmpty || _busy) return;
    setState(() {
      _allSent = null;
      _round = ShareTripRound(whatsApp: whatsApp, queue: queue);
    });
    await _sendNext();
  }

  Future<void> _sendNext() async {
    final round = _round;
    final contact = round?.next;
    if (round == null || contact == null) return;
    await _run((text) async {
      final l10n = context.l10n;
      try {
        if (round.whatsApp) {
          final opened = await ShareTripActions.sendWhatsApp(
            contact.phoneE164,
            text,
          );
          if (!opened) throw StateError('whatsapp_not_opened');
        } else {
          await ShareTripActions.sendSms(contact.phoneE164, text);
        }
        if (!mounted) return;
        setState(() {
          round.sent++;
          if (round.done) {
            _allSent = round.queue.length;
            _round = null;
          }
        });
      } catch (_) {
        if (mounted) setState(() => _note = l10n.tripSharingFailed);
      }
    });
    // The link could not be made: nothing was sent, the round stops.
    if (mounted && _round != null && _round!.sent == 0 && _note != null) {
      setState(() => _round = null);
    }
  }

  void _cancelRound() => setState(() => _round = null);

  /// The message with the trip's link, or null (and a line saying why).
  Future<String?> _message() async {
    final l10n = context.l10n;
    try {
      return l10n.shareTripMessage(await _ctl.shareLink(widget.rideId));
    } on ApiError catch (error) {
      // 403 share_trip_off and 410 (ended) show their own state.
      if (mounted &&
          error.reason != 'share_trip_off' &&
          error.statusCode != 410) {
        setState(() => _note = l10n.tripSharingFailed);
      }
    } catch (_) {
      if (mounted) setState(() => _note = l10n.tripSharingFailed);
    }
    return null;
  }

  Future<void> _run(Future<void> Function(String text) send) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final text = await _message();
      if (text != null) await send(text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(Future<void> Function(String text) action) =>
      _run((text) async {
        final l10n = context.l10n;
        try {
          await action(text);
        } catch (_) {
          if (mounted) setState(() => _note = l10n.tripSharingFailed);
        }
      });

  Future<void> _shareWith() => _send(ShareTripActions.sharer);

  Future<void> _stop() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await _ctl.stopShare(widget.rideId);
      if (mounted) setState(() => _note = l10n.shareTripStopped);
    } catch (_) {
      if (mounted) setState(() => _note = l10n.shareTripStopFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openContacts() async {
    final nav = Navigator.of(context);
    final ctl = _ctl;
    if (nav.canPop()) await popCurrentRouteAndWaitForExit(context);
    if (!nav.mounted) return;
    await nav.push(RightToLeftTransition(TripSharePage(controller: ctl)));
  }

  Widget _row(EmergencyContact contact, int i) {
    final round = _round;
    final sent = round != null && round.wasSent(contact.id);
    final next = round != null && round.next?.id == contact.id;
    final l10n = context.l10n;
    return Material(
      color: Colors.white,
      child: InkWell(
        key: ValueKey('share-trip-row-$i'),
        onTap: () => _toggle(contact),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: ShareTripInk.line)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Semantics(
                checked: _ticked.contains(contact.id),
                child: ShareTripTick(on: _ticked.contains(contact.id)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SafetyUi.text(
                        16,
                        weight: FontWeight.w500,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      SwedishPhone.display(contact.phoneE164),
                      style: SafetyUi.text(14, color: _inkSoft),
                    ),
                  ],
                ),
              ),
              if (sent)
                Row(
                  key: ValueKey('share-trip-sent-$i'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.shareTripSentMark,
                      style: SafetyUi.text(
                        13,
                        weight: FontWeight.w500,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.check_rounded, size: 15, color: _ink),
                  ],
                )
              else if (next)
                Text(
                  l10n.shareTripNextMark,
                  key: ValueKey('share-trip-next-$i'),
                  style: SafetyUi.text(
                    13,
                    weight: FontWeight.w500,
                    color: _ink,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final off = _ctl.shareRefusedFor(widget.rideId) || !_ctl.shareTripOn;
    final ended = !off && _ctl.shareEndedFor(widget.rideId);
    // "Stop sharing" shows while the server lists a live link, also one
    // this phone holds no URL for (after a reinstall).
    final sharing = _ctl.shareFor(widget.rideId)?.isActive ?? false;
    final rows = _rows;
    final count = _tickedRows.length;
    final round = _round;
    final inset = MediaQuery.paddingOf(context).bottom;
    final idle = !_busy && count > 0;
    String counted(String label) => count > 0 ? '$label ($count)' : label;
    return Material(
      color: Colors.white,
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 6, 22, 20 + inset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.shareTrip,
                      style: SafetyUi.text(
                        22,
                        weight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close_rounded, color: _ink),
                    tooltip: l10n.close,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (off)
                Text(
                  l10n.shareTripOffInZone,
                  key: const ValueKey('share-trip-off'),
                  style: SafetyUi.text(15, color: _ink, height: 1.4),
                )
              else if (ended)
                Row(
                  key: const ValueKey('share-trip-ended'),
                  children: [
                    const Icon(Icons.check_circle_rounded, color: _ink),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.shareTripEnded,
                        style: SafetyUi.text(15, color: _ink, height: 1.4),
                      ),
                    ),
                  ],
                )
              else ...[
                Text(
                  l10n.shareTripWhatTheySee,
                  style: SafetyUi.text(14.5, color: _ink, height: 1.45),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: ShareTripInk.line),
                for (var i = 0; i < rows.length; i++) _row(rows[i], i),
                Material(
                  color: Colors.white,
                  child: InkWell(
                    key: const ValueKey('share-trip-add'),
                    onTap: round == null ? _addNumber : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 22,
                            child: Icon(Icons.add_rounded, color: _ink),
                          ),
                          const SizedBox(width: 14),
                          Text(
                            l10n.shareTripAddNumber,
                            style: SafetyUi.text(
                              16,
                              weight: FontWeight.w500,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (round != null && round.last != null && round.next != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      l10n.shareTripProgress(
                        round.last!.name,
                        round.next!.name,
                        round.sent,
                        round.queue.length,
                      ),
                      key: const ValueKey('share-trip-progress'),
                      textAlign: TextAlign.center,
                      style: SafetyUi.text(14, color: _ink),
                    ),
                  )
                else if (_allSent != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      l10n.shareTripAllSent(_allSent!),
                      key: const ValueKey('share-trip-all-sent'),
                      textAlign: TextAlign.center,
                      style: SafetyUi.text(14, color: _ink),
                    ),
                  ),
                FilledButton(
                  key: const ValueKey('share-trip-whatsapp'),
                  onPressed: round != null
                      ? (_busy ? null : _sendNext)
                      : (idle ? () => _startRound(whatsApp: true) : null),
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: ShareTripInk.disabled,
                    disabledForegroundColor: const Color(0xFF8A8A8A),
                    minimumSize: const Size.fromHeight(54),
                    shape: const StadiumBorder(),
                    textStyle: SafetyUi.text(16, weight: FontWeight.w600),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (round != null && !round.whatsApp)
                        const SmsLogo(size: 20)
                      else
                        WhatsAppLogo(size: 22, faded: round == null && !idle),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          round != null && round.next != null
                              ? l10n.shareTripContinueTo(round.next!.name)
                              : counted(l10n.shareTripViaWhatsApp),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  key: ValueKey(
                    round != null ? 'share-trip-cancel' : 'share-trip-sms',
                  ),
                  onPressed: round != null
                      ? _cancelRound
                      : (idle ? () => _startRound(whatsApp: false) : null),
                  style: TextButton.styleFrom(
                    foregroundColor: _ink,
                    disabledForegroundColor: const Color(0xFF8A8A8A),
                    minimumSize: const Size.fromHeight(48),
                    textStyle: SafetyUi.text(16, weight: FontWeight.w500),
                  ),
                  child: round != null
                      ? Text(l10n.cancel)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SmsLogo(size: 22, faded: !idle),
                            const SizedBox(width: 10),
                            Text(counted(l10n.shareTripSms)),
                          ],
                        ),
                ),
                // Kept, not shown (owner 2026-11-29, Rule 21).
                if (_showShareWith) ...[
                  if (rows.isEmpty)
                    TextButton(
                      key: const ValueKey('share-trip-contacts'),
                      style: TextButton.styleFrom(foregroundColor: _ink),
                      onPressed: _openContacts,
                      child: Text(l10n.shareTrusted),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('share-trip-with'),
                    onPressed: _busy ? null : _shareWith,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: _ink,
                      side: const BorderSide(color: _ink),
                    ),
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(l10n.shareTripWith),
                  ),
                ],
                if (sharing) ...[
                  TextButton(
                    key: const ValueKey('share-trip-stop'),
                    onPressed: _busy ? null : _stop,
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      foregroundColor: _ink,
                    ),
                    child: Text(l10n.shareTripStop),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  l10n.shareTripEndsAtDropoff,
                  textAlign: TextAlign.center,
                  style: SafetyUi.text(13, color: _inkSoft),
                ),
              ],
              if (_note != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _note!,
                    key: const ValueKey('share-trip-note'),
                    textAlign: TextAlign.center,
                    style: SafetyUi.text(
                      13.5,
                      weight: FontWeight.w500,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

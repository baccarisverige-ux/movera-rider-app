import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/features/safety/presentation/how_movera_protects_page.dart';
import 'package:movera_rider/features/safety/presentation/pin_verification_page.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_page.dart';
import 'package:movera_rider/features/safety/presentation/safety_tips_page.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

class SafetyHub extends StatefulWidget {
  const SafetyHub({super.key, this.controller});

  final SafetyController? controller;

  @override
  State<SafetyHub> createState() => _SafetyHubState();
}

class _SafetyHubState extends State<SafetyHub> {
  late final SafetyController _ctl;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _ctl = widget.controller ?? SafetyController.shared;
    _ctl.addListener(_onChange);
    _ctl.load();
  }

  @override
  void dispose() {
    _ctl.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _open(Widget page) async {
    if (_opening) return;
    _opening = true;
    try {
      await Navigator.push(context, RightToLeftTransition(page));
    } finally {
      _opening = false;
    }
    // Reload in the background so the rows take taps at once after back.
    if (mounted) unawaited(_ctl.load());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return RiderPageFrame(
      backLabel: l.back,
      onBack: () => Navigator.pop(context),
      child: ListView(
        padding: EdgeInsets.only(bottom: RiderPageFrame.end(context, 32)),
        children: [
          RiderPageHead(
            title: l.safetyTitle,
            subtitle: l.safetyHubTagline,
            sticker: RiderSticker.shield,
          ),
          if (!_ctl.serverKeepsSettings) ...[
            const SizedBox(height: 10),
            RiderRowCard(
              key: const ValueKey<String>('safety-not-on-server'),
              children: [
                RiderFreeRow(
                  leading: const RiderStickerIcon(RiderSticker.info),
                  children: [
                    Text(l.safetyNotOnServer, style: RiderTextCard.bodyStyle),
                  ],
                ),
              ],
            ),
          ],
          RiderGroupHeading(l.safetyPreferences),
          RiderRowCard(
            lineStart: RiderRoomyRow.lineStart,
            children: [
              // v0.18.175 (owner 2026-11-28 "the Safety PIN row always
              // shows"; replaces G1's hiding): the rider can turn the PIN
              // on for all his rides even where the area does not ask.
              _SafetyLookRow(
                sticker: RiderSticker.pinPink,
                title: l.safetyPinTitle,
                subtitle: l.safetyPinSubtitle,
                status: _ctl.pinStatusLabel(),
                onTap: () => _open(PinVerificationPage(controller: _ctl)),
              ),
              _SafetyLookRow(
                sticker: RiderSticker.people,
                title: l.safetyContactsTitle,
                subtitle: l.safetyContactsSubtitle,
                status: _ctl.contactsStatusLabel(),
                onTap: () => _open(EmergencyContactsPage(controller: _ctl)),
              ),
              _SafetyLookRow(
                sticker: RiderSticker.share,
                title: l.safetyShareTitle,
                subtitle: l.safetyShareSubtitle,
                status: _ctl.shareStatusLabel(),
                onTap: () => _open(TripSharePage(controller: _ctl)),
              ),
              _SafetyLookRow(
                sticker: RiderSticker.car,
                title: l.rideCheckTitle,
                subtitle: l.safetyRideCheckSubtitle,
                status: _ctl.rideCheckStatusLabel(),
                onTap: () => _open(RideCheckPage(controller: _ctl)),
              ),
            ],
          ),
          RiderGroupHeading(l.safetyResources),
          RiderRowCard(
            lineStart: RiderRoomyRow.lineStart,
            children: [
              _SafetyLookRow(
                sticker: RiderSticker.bulb,
                title: l.safetyTipsTitle,
                subtitle: l.safetyTipsSubtitle,
                onTap: () => _open(const SafetyTipsPage()),
              ),
              _SafetyLookRow(
                sticker: RiderSticker.shield,
                title: l.safetyProtectsTitle,
                subtitle: l.safetyProtectsSubtitle,
                onTap: () => _open(const HowMoveraProtectsPage()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A row of the Safety page; a screen reader hears title, line and status
/// as one, as before (UI-7).
class _SafetyLookRow extends StatelessWidget {
  const _SafetyLookRow({
    required this.sticker,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.status,
  });

  final RiderSticker sticker;
  final String title;
  final String subtitle;
  final String? status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: [
      title,
      subtitle,
      ?status,
    ].where((part) => part.trim().isNotEmpty).join(', '),
    onTap: onTap,
    child: ExcludeSemantics(
      child: RiderRoomyRow(
        sticker: sticker,
        title: title,
        subtitle: subtitle,
        value: (status ?? '').trim().isEmpty ? null : status,
        onTap: onTap,
      ),
    ),
  );
}

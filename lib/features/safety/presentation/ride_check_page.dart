import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

class RideCheckPage extends StatefulWidget {
  const RideCheckPage({super.key, required this.controller});
  final SafetyController controller;

  @override
  State<RideCheckPage> createState() => _RideCheckPageState();
}

class _RideCheckPageState extends State<RideCheckPage> {
  SafetyController get _ctl => widget.controller;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onChange);
  }

  @override
  void dispose() {
    _ctl.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final policy = _ctl.rideCheckPolicy;
    final on = policy.enabled;
    final t = policy.triggers;
    return SafetyLookScaffold(
      title: context.l10n.rideCheckTitle,
      children: [
        RiderLeadCard(
          picture: const RiderSafetyArt(RiderSafetyPicture.route),
          text: context.l10n.rcPageIntro,
        ),
        const SizedBox(height: 6),
        // Draft #672 (check 2026-11-20): movera-server keeps no such rider
        // setting, so live the switch could only fail. Like the PIN
        // switch it shows only where the setting is served (demo, tests).
        if (_ctl.serverKeepsSettings)
          RiderInsideRow(
            title: context.l10n.rcAlertsToggle,
            end: Switch.adaptive(
              value: on,
              onChanged: (value) => runSafetyChange(
                context,
                _ctl,
                () => _ctl.setRideCheck(value),
              ),
            ),
          ),
        RiderInsideHeading(context.l10n.rcLooksFor),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            context.l10n.rcSetByMovera,
            style: RiderRow.subtitleStyle,
          ),
        ),
        Column(
          children: [
            _trigger(
              context.l10n.rcFinishedFarTitle,
              context.l10n.rcInfoFinishedFar,
              t.droppedFarEnabled,
            ),
            _trigger(
              context.l10n.rcTriggerLongStop,
              context.l10n.rcInfoLongStop,
              t.longStopEnabled,
            ),
            _trigger(
              context.l10n.rcTriggerOffRoute,
              context.l10n.rcInfoOffRoute,
              t.offRouteEnabled,
            ),
          ],
        ),
        // Contract 0.18.233 (crashCheckOn): no text promises a crash
        // check, so rcCrashBody is not shown.
        RiderInsideHeading(context.l10n.rcWhatHappens),
        for (final text in [
          context.l10n.rcWhatHappensBody1,
          context.l10n.rcWhatHappensBody2,
        ])
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text(text, style: RiderTextPart.bodyStyle),
          ),
      ],
    );
  }

  Widget _trigger(String title, String body, bool on) => RiderInsideRow(
    title: title,
    subtitle: body,
    end: Text(
      on ? context.l10n.on : context.l10n.off,
      style: SafetyLook.text(
        13,
        weight: FontWeight.w600,
        color: on ? RiderLook.blueText : SafetyLook.muted,
      ),
    ),
  );
}

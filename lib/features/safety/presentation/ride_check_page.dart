import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';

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
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          const Center(child: RiderSafetyArt(RiderSafetyPicture.route)),
          const SizedBox(height: 16),
          Text(
            context.l10n.rcPageIntro,
            textAlign: TextAlign.center,
            style: SafetyLook.text(15, color: SafetyLook.lead, height: 1.45),
          ),
          const SizedBox(height: 20),
          // Draft #672 (check 2026-11-20): movera-server keeps no such rider
          // setting, so live the switch could only fail. Like the PIN
          // switch it shows only where the setting is served (demo, tests).
          if (_ctl.serverKeepsSettings) ...[
            Container(
              decoration: SafetyLook.card(),
              padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.rcAlertsToggle,
                      style: SafetyLook.text(15.5, weight: FontWeight.w500),
                    ),
                  ),
                  Switch.adaptive(
                    value: on,
                    onChanged: (value) => runSafetyChange(
                      context,
                      _ctl,
                      () => _ctl.setRideCheck(value),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
          Container(
            decoration: SafetyLook.card(),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.rcLooksFor,
                  style: SafetyLook.text(15, weight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.rcSetByMovera,
                  style: SafetyLook.text(12.5, color: SafetyLook.muted),
                ),
                const SizedBox(height: 6),
                _TriggerLine(
                  title: context.l10n.rcFinishedFarTitle,
                  body: context.l10n.rcInfoFinishedFar,
                  on: t.droppedFarEnabled,
                ),
                _TriggerLine(
                  title: context.l10n.rcTriggerLongStop,
                  body: context.l10n.rcInfoLongStop,
                  on: t.longStopEnabled,
                ),
                _TriggerLine(
                  title: context.l10n.rcTriggerOffRoute,
                  body: context.l10n.rcInfoOffRoute,
                  on: t.offRouteEnabled,
                ),
                // Contract 0.18.233 (crashCheckOn): no text promises a crash
                // check, so rcCrashBody is not shown.
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: SafetyLook.card(),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.rcWhatHappens,
                  style: SafetyLook.text(15, weight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.rcWhatHappensBody1,
                  style: SafetyLook.text(
                    13.5,
                    color: SafetyLook.muted,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.rcWhatHappensBody2,
                  style: SafetyLook.text(
                    13.5,
                    color: SafetyLook.muted,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TriggerLine extends StatelessWidget {
  const _TriggerLine({
    required this.title,
    required this.body,
    required this.on,
  });

  final String title;
  final String body;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: SafetyLook.text(14, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: SafetyLook.text(
                    13,
                    color: SafetyLook.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            on ? context.l10n.on : context.l10n.off,
            style: SafetyLook.text(
              13,
              weight: FontWeight.w600,
              color: on ? RiderLook.blueText : SafetyLook.muted,
            ),
          ),
        ],
      ),
    );
  }
}

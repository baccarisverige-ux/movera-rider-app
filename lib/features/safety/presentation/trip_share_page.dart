import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/safety_preferences.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_empty_state.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

class TripSharePage extends StatefulWidget {
  const TripSharePage({super.key, required this.controller});
  final SafetyController controller;

  @override
  State<TripSharePage> createState() => _TripSharePageState();
}

class _TripSharePageState extends State<TripSharePage> {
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

  /// rider-85: the selection list and the contact's "Share trips" are
  /// saved together. A failure is shown to the rider, and when only the
  /// second save fails the first is undone, so the two stay in step.
  Future<void> _setShared(EmergencyContact contact, bool value) async {
    final previous = [..._ctl.preferences.tripShareContactIds];
    final selected = [
      for (final id in previous)
        if (id != contact.id) id,
      if (value) contact.id,
    ];
    await _ctl.setTripShare(contactIds: selected);
    if (_ctl.error != null) {
      _showFailure();
      return;
    }
    try {
      await _ctl.editContact(contact.copyWith(shareTrips: value));
    } catch (_) {
      await _ctl.setTripShare(contactIds: previous);
      _showFailure();
    }
  }

  void _showFailure() {
    if (!mounted) return;
    MoveraToast.show(context, context.l10n.safetyShareUpdateFailed);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _ctl.preferences;
    final shareable = _ctl.contacts.where((c) => c.isEnabled).toList();
    return SafetyLookScaffold(
      title: context.l10n.safetyShareTitle,
      children: [
        RiderLeadCard(
          picture: const RiderSafetyArt(RiderSafetyPicture.plane),
          text: context.l10n.shareIntro,
        ),
        const SizedBox(height: 6),
        RiderInsideRow(
          title: context.l10n.protectSharingTitle,
          end: Switch.adaptive(
            value: prefs.tripShareEnabled,
            onChanged: (value) => runSafetyChange(
              context,
              _ctl,
              () => _ctl.setTripShare(enabled: value),
            ),
          ),
        ),
        SwitchListTile.adaptive(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: RiderLook.side,
          ),
          title: Text(
            context.l10n.shareAuto,
            style: RiderInsideRow.titleStyle(),
          ),
          subtitle: Text(
            context.l10n.shareAutoBody,
            style: RiderRow.subtitleStyle,
          ),
          value: prefs.tripShareMode == TripShareMode.auto,
          onChanged: prefs.tripShareEnabled
              ? (value) => runSafetyChange(
                  context,
                  _ctl,
                  () => _ctl.setTripShare(
                    mode: value ? TripShareMode.auto : TripShareMode.manual,
                  ),
                )
              : null,
        ),
        const RiderInsideLine(),
        RiderInsideHeading(context.l10n.shareTrusted),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 4),
          child: Text(
            context.l10n.shareLinkNote,
            style: RiderRow.subtitleStyle,
          ),
        ),
        if (shareable.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: RiderEmptyState(
              compact: true,
              sticker: RiderSticker.people,
              title: context.l10n.shareEmptyTitle,
              message: context.l10n.shareEmptyBody,
              actionLabel: context.l10n.shareAddContact,
              onAction: () {
                Navigator.push(
                  context,
                  RightToLeftTransition(
                    EmergencyContactsPage(controller: _ctl),
                  ),
                );
              },
            ),
          )
        else
          Column(
            children: [
              for (final contact in shareable) ...[
                CheckboxListTile(
                  contentPadding: const EdgeInsets.only(left: 16, right: 6),
                  value:
                      prefs.tripShareContactIds.contains(contact.id) ||
                      contact.shareTrips,
                  activeColor: RiderLook.blue,
                  title: Text(contact.name, style: RiderInsideRow.titleStyle()),
                  // rider-u218: as on Emergency contacts.
                  subtitle: Text(
                    relationshipLabel(contact.relationship),
                    style: RiderRow.subtitleStyle,
                  ),
                  onChanged: prefs.tripShareEnabled
                      ? (value) => _setShared(contact, value == true)
                      : null,
                ),
                const RiderInsideLine(),
              ],
            ],
          ),
      ],
    );
  }
}

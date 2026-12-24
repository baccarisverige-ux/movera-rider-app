import 'package:movera_rider/app/config/demo_features.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key, this.controller});

  final ProfileController? controller;

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  bool get _promoSwitches => DemoFeatures.on;

  late final ProfileController _profile;

  @override
  void initState() {
    super.initState();
    _profile = widget.controller ?? AppScope.instance.profile;
    _profile.addListener(_refresh);
  }

  @override
  void dispose() {
    _profile.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// rider-u150: a save the server refused is undone and said so, instead
  /// of escaping the switch as an unhandled error. rider-u154: each switch
  /// changes the profile as it is now, not the copy this page was built
  /// from.
  Future<void> _save(RiderProfileData next) async {
    try {
      await _profile.update(next);
    } catch (_) {
      if (mounted) MoveraToast.show(context, context.l10n.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = _profile.profile;
    return RiderPageFrame(
      backLabel: context.l10n.back,
      onBack: () => Navigator.maybePop(context),
      child: ListView(
        padding: EdgeInsets.only(bottom: RiderPageFrame.end(context)),
        children: [
          RiderPageHead(
            title: context.l10n.accountPrivacy,
            subtitle: context.l10n.privacyBody,
            sticker: RiderSticker.lock,
          ),
          const SizedBox(height: 10),
          RiderRowCard(
            lineStart: RiderRoomyRow.lineStart,
            children: [
              RiderRoomyRow(
                sticker: RiderSticker.info,
                title: context.l10n.accountPrivacyNotice,
                subtitle: context.l10n.privacyNoticeBody,
                onTap: () {
                  Navigator.push(
                    context,
                    RightToLeftTransition(
                      const AccountLegalPage(kind: 'privacy'),
                    ),
                  );
                },
              ),
            ],
          ),
          RiderGroupHeading(context.l10n.howWeReachYou),
          RiderRowCard(
            lineStart: RiderRoomyRow.lineStart,
            children: [
              MergeSemantics(
                child: RiderRoomyRow(
                  sticker: RiderSticker.bell,
                  title: context.l10n.rideUpdates,
                  subtitle: context.l10n.rideUpdatesBody,
                  trailing: Switch.adaptive(
                    value: ride.rideUpdates,
                    activeThumbColor: Colors.white,
                    activeTrackColor: RiderLook.blue,
                    onChanged: (on) =>
                        _save(_profile.profile.copyWith(rideUpdates: on)),
                  ),
                ),
              ),
              // Audit M6 / G13 Q-C: nothing sends e-mail updates or offers
              // yet (promotions are hidden until later): demo builds only.
              if (_promoSwitches)
                MergeSemantics(
                  child: RiderRoomyRow(
                    sticker: RiderSticker.mail,
                    title: context.l10n.email,
                    subtitle: context.l10n.emailBody,
                    trailing: Switch.adaptive(
                      value: ride.emailUpdates,
                      activeThumbColor: Colors.white,
                      activeTrackColor: RiderLook.blue,
                      onChanged: (on) =>
                          _save(_profile.profile.copyWith(emailUpdates: on)),
                    ),
                  ),
                ),
              if (_promoSwitches)
                MergeSemantics(
                  child: RiderRoomyRow(
                    sticker: RiderSticker.star,
                    title: context.l10n.offers,
                    subtitle: context.l10n.offersBody,
                    trailing: Switch.adaptive(
                      value: ride.promotions,
                      activeThumbColor: Colors.white,
                      activeTrackColor: RiderLook.blue,
                      onChanged: (on) =>
                          _save(_profile.profile.copyWith(promotions: on)),
                    ),
                  ),
                ),
            ],
          ),
          RiderGroupHeading(context.l10n.appsWithAccess),
          RiderRowCard(
            lineStart: RiderRoomyRow.lineStart,
            children: [
              RiderRoomyRow(
                sticker: RiderSticker.apps,
                title: context.l10n.noConnectedApps,
                subtitle: context.l10n.noConnectedAppsBody,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

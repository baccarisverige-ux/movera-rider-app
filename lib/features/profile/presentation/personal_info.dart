import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/profile/presentation/contact_change.dart';
import 'package:movera_rider/features/profile/presentation/language_picker.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

class PersonalInfoPage extends StatefulWidget {
  const PersonalInfoPage({
    super.key,
    this.controller,
    this.securityController,
    this.contactPost,
  });

  final ProfileController? controller;
  final AccountSecurityController? securityController;

  /// The phone / e-mail change requests; the app's API when null (tests
  /// pass their own).
  final ContactPost? contactPost;

  @override
  State<PersonalInfoPage> createState() => _PersonalInfoPageState();
}

class _PersonalInfoPageState extends State<PersonalInfoPage> {
  late final ProfileController _profile;
  late final AccountSecurityController _security;

  @override
  void initState() {
    super.initState();
    _profile = widget.controller ?? AppScope.instance.profile;
    _security = widget.securityController ?? AppScope.instance.accountSecurity;
    _profile.addListener(_refresh);
    _security.addListener(_refresh);
    if (_security.state == null && !_security.loading) {
      unawaited(_security.load());
    }
  }

  @override
  void dispose() {
    _profile.removeListener(_refresh);
    _security.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// FLOW-15: a failed save used to escape the tap as an unhandled error.
  Future<void> _save(RiderProfileData next) async {
    try {
      await _profile.update(next);
    } catch (_) {
      if (mounted) {
        MoveraToast.show(context, context.l10n.saveFailed);
      }
    }
  }

  String _valueOrNotAdded(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? context.l10n.notAdded : trimmed;
  }

  String? _serverContact(
    String value, {
    required bool verified,
    required bool known,
    required String unavailableLabel,
  }) {
    // G21 follow-up: still loading (spinner below) is not a failure.
    if (_security.loading && _security.state == null) return null;
    if (!_security.available || _security.state == null) {
      return unavailableLabel;
    }
    if (value.trim().isEmpty) return context.l10n.notAdded;
    // G21: the rider profile does not say whether the phone is verified;
    // G30 (contract v0.18.76): it does say it for the e-mail.
    if (!known) return value.trim();
    return verified
        ? context.l10n.valueVerified(value)
        : context.l10n.valueNotVerified(value);
  }

  /// The phone or the e-mail; "Verified" after it is green (the picture).
  Widget _contactRow({
    required RiderLineIcon icon,
    required String title,
    required String? words,
    required bool verified,
    required VoidCallback onTap,
  }) {
    final at = words?.lastIndexOf(' · ') ?? -1;
    return RiderLineRow(
      icon: icon,
      trailing: const RiderChevron(),
      onTap: onTap,
      words: [
        RiderWholeWords(
          title,
          style: RiderLineRow.titleStyleOf(FontWeight.w400),
        ),
        if (words != null && (!verified || at < 0))
          Text(words, style: RiderRow.subtitleStyle)
        else if (words != null)
          Text.rich(
            TextSpan(
              text: words.substring(0, at + 3),
              children: [
                TextSpan(
                  text: words.substring(at + 3),
                  style: const TextStyle(color: Color(0xFF256B41)),
                ),
              ],
            ),
            style: RiderRow.subtitleStyle,
          ),
      ],
    );
  }

  /// Decision driver-g1: phone / e-mail changed by the rider (code to the
  /// new one), then the account read again. G30 (contract v0.18.76
  /// `emailVerified.apps.rider`): a Not verified e-mail opens the code check
  /// of that address (filled, read-only).
  Future<void> _changeContact(ContactKind kind) async {
    final post =
        widget.contactPost ??
        (String path, Map<String, dynamic> body) =>
            AppScope.instance.api.post(path, body: body);
    final account = _security.state;
    final verifyCurrent =
        kind == ContactKind.email &&
            account != null &&
            account.emailVerificationKnown &&
            !account.emailVerified &&
            account.email.trim().isNotEmpty
        ? account.email.trim()
        : null;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ContactChangePage(
          kind: kind,
          verifyCurrent: verifyCurrent,
          currentPhone: account?.phone,
          post: post,
          onSaved: _security.load,
        ),
      ),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final ride = _profile.profile;
    final account = _security.state;
    final hasPhoto = ride.photoAsset.trim().isNotEmpty;

    return RiderFixedTopPage(
      title: context.l10n.accountPersonalInfo,
      backLabel: context.l10n.back,
      onBack: () => Navigator.maybePop(context),
      child: ListView(
        padding: EdgeInsets.only(
          top: RiderFixedTopPage.over(context) + RiderTopCard.over,
          bottom: RiderPageFrame.end(context),
        ),
        children: [
          RiderTopCard(
            sticker: RiderSticker.person,
            text: context.l10n.personalInfoBody,
          ),
          const SizedBox(height: 40 / 3),
          // Her photo, when there is one (the pictures show none).
          if (hasPhoto) ...[
            Center(
              child: AccountInitials(
                name: ride.name,
                photoAsset: ride.photoAsset,
                size: 88,
              ),
            ),
            const SizedBox(height: 16),
          ],
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.nameTag,
                title: context.l10n.name,
                subtitle: _valueOrNotAdded(ride.name),
                onTap: () async {
                  final next = await showAccountTextEditor(
                    context,
                    title: context.l10n.name,
                    value: ride.name,
                    emptyError: context.l10n.enterYourName,
                    // rider-u78: the server refuses a longer name.
                    maxLength: RiderProfileData.maxNameLength,
                  );
                  if (next != null && next.isNotEmpty) {
                    // rider-r3-9: from the profile as it is now, not as it
                    // was at build time (a gender save may still be on its
                    // way and has not rebuilt this page yet).
                    await _save(_profile.profile.copyWith(name: next));
                  }
                },
              ),
              RiderLineRow(
                icon: RiderLineIcon.gender,
                title: context.l10n.gender,
                subtitle: _valueOrNotAdded(
                  ride.gender == 'Woman'
                      ? context.l10n.genderWoman
                      : ride.gender == 'Man'
                      ? context.l10n.genderMan
                      : '',
                ),
                onTap: () async {
                  final next = await showAccountChoice(
                    context,
                    title: context.l10n.gender,
                    sticker: RiderSticker.gender,
                    options: const ['Woman', 'Man'],
                    selected: ride.gender,
                    labelOf: (g) => g == 'Woman'
                        ? context.l10n.genderWoman
                        : context.l10n.genderMan,
                  );
                  if (next != null) {
                    await _save(_profile.profile.copyWith(gender: next));
                  }
                },
              ),
              _contactRow(
                icon: RiderLineIcon.phone,
                title: context.l10n.phone,
                words: _serverContact(
                  account?.phone ?? '',
                  verified: account?.phoneVerified == true,
                  known: account?.phoneVerificationKnown == true,
                  unavailableLabel: context.l10n.serverPhoneUnavailable,
                ),
                verified: account?.phoneVerified == true,
                onTap: () => _changeContact(ContactKind.phone),
              ),
              _contactRow(
                icon: RiderLineIcon.mail,
                title: context.l10n.email,
                words: _serverContact(
                  account?.email ?? '',
                  verified: account?.emailVerified == true,
                  known: account?.emailVerificationKnown == true,
                  unavailableLabel: context.l10n.serverEmailStatusUnavailable,
                ),
                verified: account?.emailVerified == true,
                onTap: () => _changeContact(ContactKind.email),
              ),
              RiderLineRow(
                icon: RiderLineIcon.globe,
                title: context.l10n.language,
                subtitle: AppScope.instance.language.language.label,
                onTap: () async {
                  await pickAppLanguage(context, profile: _profile);
                  _refresh();
                },
              ),
            ],
          ),
          if (_security.loading && account == null) ...[
            const SizedBox(height: 14),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }
}

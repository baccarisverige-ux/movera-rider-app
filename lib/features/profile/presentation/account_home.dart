import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/app_language_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/fee_payment/domain/fees_payable_by_card.dart';
import 'package:movera_rider/features/fee_payment/presentation/pay_fee_button.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/features/profile/presentation/account_checkup.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/profile/presentation/app_version_line.dart';
import 'package:movera_rider/features/profile/presentation/delete_account.dart';
import 'package:movera_rider/features/profile/presentation/language_picker.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/profile/presentation/privacy.dart';
import 'package:movera_rider/features/profile/presentation/security.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';

class AccountHomePage extends StatefulWidget {
  const AccountHomePage({
    super.key,
    this.controller,
    this.securityController,
    this.language,
  });

  final ProfileController? controller;
  final AccountSecurityController? securityController;

  /// The app language (Q48); the app's own when null.
  final AppLanguageController? language;

  @override
  State<AccountHomePage> createState() => _AccountHomePageState();
}

class _AccountHomePageState extends State<AccountHomePage> {
  late final ProfileController _profile;
  late final AccountSecurityController _security;
  late final AppLanguageController _language;

  @override
  void initState() {
    super.initState();
    _profile = widget.controller ?? AppScope.instance.profile;
    _security = widget.securityController ?? AppScope.instance.accountSecurity;
    _language = widget.language ?? AppScope.instance.language;
    _language.addListener(_refresh);
    _profile.addListener(_refresh);
    _security.addListener(_refresh);
    if (_security.state == null && !_security.loading) {
      unawaited(_security.load());
    }
  }

  @override
  void dispose() {
    _language.removeListener(_refresh);
    _profile.removeListener(_refresh);
    _security.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// rider-u125: [name] lets pushPageOnce see the page is already open.
  Future<void> _open(Widget page, {String? name}) {
    return Navigator.push(
      context,
      RightToLeftTransition(page, settings: RouteSettings(name: name)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = _profile.profile;
    // D-024: invite the rider to fill it in rather than a placeholder.
    final name = ride.name.trim().isEmpty
        ? context.l10n.accountAddYourName
        : ride.name;
    final hasPhoto = ride.photoAsset.trim().isNotEmpty;
    final security = _security.available ? _security.state : null;
    // G21 follow-up: while the first read is on its way nothing has failed
    // yet, so no error line and no finish card (they showed on every open).
    final waiting = security == null && _security.loading;
    final email = waiting
        ? null
        : security == null
        ? context.l10n.serverEmailUnavailable
        : security.email.trim().isEmpty
        ? context.l10n.emailNotAdded
        // G30 (contract v0.18.76): the rider profile says it.
        : !security.emailVerificationKnown
        ? security.email.trim()
        : security.emailVerified
        ? context.l10n.valueVerified(security.email)
        : context.l10n.valueNotVerified(security.email);
    // G21: nothing to finish when the server offers neither 2-step nor a
    // recovery phone (live today); a failed read still says so.
    final checkupComplete =
        waiting ||
        security?.checkupComplete == true ||
        (security != null && !security.offersCheckup);

    return RiderFixedTopPage(
      title: context.l10n.navAccount,
      backLabel: context.l10n.back,
      // maybePop: a page can hold Back while it is busy.
      onBack: () => Navigator.maybePop(context),
      child: ListView(
        padding: EdgeInsets.only(
          top: RiderFixedTopPage.over(context) + 14,
          bottom: RiderPageFrame.end(context),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              context.l10n.accountHeadlineBody,
              style: RiderPageHead.subtitleStyle.copyWith(fontSize: 40 / 3),
            ),
          ),
          const SizedBox(height: 26 / 3),
          _who(name, email, hasPhoto ? ride.photoAsset : null),
          const SizedBox(height: 56 / 3),
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.user,
                title: context.l10n.accountPersonalInfo,
                heard: context.l10n.accountPersonalInfoBody,
                onTap: () => _open(
                  PersonalInfoPage(
                    controller: _profile,
                    securityController: _security,
                  ),
                ),
              ),
              if (_security.built)
                RiderLineRow(
                  icon: RiderLineIcon.shieldCheck,
                  title: context.l10n.accountSecurity,
                  heard: context.l10n.accountSecurityBody,
                  onTap: () =>
                      _open(SecurityPage(securityController: _security)),
                ),
              // Face ID / fingerprint: hidden without it on this phone.
              BiometricSettingRow(
                line: (drawing, title, toggle) => RiderLineRow(
                  drawing: drawing,
                  title: title,
                  trailing: toggle,
                ),
              ),
              RiderLineRow(
                icon: RiderLineIcon.lock,
                title: context.l10n.accountPrivacy,
                heard: context.l10n.accountPrivacyBody,
                onTap: () => _open(PrivacyPage(controller: _profile)),
              ),
              // Q48: the choice wins over the zone default.
              RiderLineRow(
                key: const ValueKey('account-language'),
                icon: RiderLineIcon.globe,
                title: context.l10n.language,
                value: _language.language.name,
                heard: _language.language.label,
                onTap: () => pickAppLanguage(
                  context,
                  language: _language,
                  profile: _profile,
                ),
              ),
            ],
          ),
          // v0.18.7 (Q3): unpaid cash fees, one line per currency; a
          // Swedish debt is never added to a French ride.
          ValueListenableBuilder<RiderOutstanding>(
            valueListenable: RiderOutstanding.current,
            builder: (context, owed, _) {
              if (!owed.owesAnything) return const SizedBox.shrink();
              return Column(
                key: const ValueKey('account-outstanding'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final money in owed.byCurrency)
                    RiderLineRow(
                      icon: RiderLineIcon.document,
                      title: context.l10n.accountOutstandingFees,
                      subtitle: context.l10n.outstandingInCurrency(
                        formatMoney(money),
                        money.currency,
                      ),
                    ),
                  // v0.18.136 stripeFees (DRAFT): pay an owed fee by card
                  // or Apple Pay, for the server's amount only.
                  ValueListenableBuilder<FeesPayableByCard>(
                    valueListenable: FeesPayableByCard.current,
                    builder: (context, payable, _) => payable.items.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            key: const ValueKey('account-fees-payable'),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final fee in payable.items)
                                  PayFeeButton(fee: fee),
                              ],
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
          if (!checkupComplete)
            RiderLineRow(
              icon: RiderLineIcon.shieldCheck,
              title: context.l10n.accountFinish,
              subtitle: security == null
                  ? context.l10n.securityStatusUnavailableDot
                  : context.l10n.accountFinishBody,
              onTap: () => _open(
                AccountCheckupPage(
                  controller: _profile,
                  securityController: _security,
                ),
              ),
            ),
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.shieldCheck,
                title: context.l10n.accountSafety,
                heard: context.l10n.accountSafetyBody,
                onTap: () => _open(const SafetyHub(), name: AppRoutes.safety),
              ),
              RiderLineRow(
                icon: RiderLineIcon.chat,
                title: context.l10n.menuSupport,
                heard: context.l10n.accountSupportBody,
                onTap: () => _open(const SupportHome()),
              ),
              RiderLineRow(
                icon: RiderLineIcon.document,
                title: context.l10n.accountTerms,
                heard: context.l10n.accountTermsBody,
                onTap: () => _open(const AccountLegalPage(kind: 'terms')),
              ),
              RiderLineRow(
                icon: RiderLineIcon.info,
                title: context.l10n.accountPrivacyNotice,
                heard: context.l10n.accountPrivacyNoticeBody,
                onTap: () => _open(const AccountLegalPage(kind: 'privacy')),
              ),
            ],
          ),
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.signOut,
                title: context.l10n.accountSignOut,
                heard: context.l10n.accountSignOutBody,
                onTap: () => unawaited(confirmAndSignOut(context)),
              ),
              RiderLineRow(
                icon: RiderLineIcon.bin,
                title: context.l10n.accountDelete,
                last: true,
                heard: context.l10n.accountDeleteBody,
                onTap: () => _open(const DeleteAccountPage()),
              ),
            ],
          ),
          // Owner 2026-11-11 (v0.18.66 §87): "Version 1.0.0 (583)".
          const AppVersionLine(),
        ],
      ),
    );
  }

  /// Who is signed in: the rider's photo or the drawing, the name, the
  /// e-mail as the server says it.
  Widget _who(String name, String? email, String? photo) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: RiderGreyCard(
      margin: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 80),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44 / 3, vertical: 10),
          child: Row(
            children: [
              if (photo == null)
                const RiderStickerIcon(RiderSticker.person, size: 52)
              else
                AccountInitials(name: name, photoAsset: photo, size: 52),
              const SizedBox(width: 52 / 3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: moveraFont(
                        fontSize: 15,
                        height: 62 / 45,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.5 / 3,
                        color: RiderLook.ink,
                      ),
                    ),
                    if (email != null)
                      RiderWholeWords(
                        email,
                        style: moveraFont(
                          fontSize: 43 / 3,
                          height: 62 / 43,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                          // A little darker than the kit's blue: 4.5 to 1
                          // on the grey card.
                          color: const Color(0xFF1B65C5),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

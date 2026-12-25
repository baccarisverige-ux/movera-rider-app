import 'package:movera_rider/app/config/demo_features.dart';

import 'dart:async';

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/history/presentation/ride_history_result.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/profile/presentation/app_version_line.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/features/profile/presentation/language_picker.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/profile/presentation/privacy.dart';
import 'package:movera_rider/features/profile/presentation/refer_and_earn.dart';
import 'package:movera_rider/features/profile/presentation/security.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_details_sheet.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';

/// The rider's menu as a full-screen page: name and photo over the city,
/// Where to, Wallet, three tiles, Support, the cards and the account rows
/// (rider look, approved 2026-12-24). The unDraw pictures it showed before
/// stay in assets/images/menu.
class RiderMenuPage extends StatelessWidget {
  const RiderMenuPage({super.key, this.onStartBooking, this.onSchedule});

  /// Called when the rider wants to book from here (the Where to card, or
  /// Ride History's empty-state "Book a ride"): the menu leaves first and
  /// Home opens Where to.
  final VoidCallback? onStartBooking;

  /// Called from the Later chip: the menu leaves and Home opens Book for
  /// later.
  final VoidCallback? onSchedule;

  static Future<void> open(
    BuildContext context, {
    VoidCallback? onStartBooking,
    VoidCallback? onSchedule,
  }) {
    return Navigator.of(context).push(
      RightToLeftTransition(
        RiderMenuPage(onStartBooking: onStartBooking, onSchedule: onSchedule),
      ),
    );
  }

  /// BQ-V46 (G7; owner 2026-11-11 set 2 "App version + build number inside
  /// both apps": "Yes, both apps"): "Movera Rider 1.4.0 (583)", read from
  /// the build ([appVersion], `MOVERA_APP_VERSION`, the same source as the
  /// Account "Version x (build)" line); was its own hard-coded '1.0.0'.
  static String versionText(String raw, [AppLocalizations? l10n]) =>
      (l10n ?? L10n.current).menuAppVersion(AppVersionLine.short(raw));

  /// rider-u125: [name] lets pushPageOnce (a push tap, the Safety bridge)
  /// see the page is already open instead of stacking a second copy.
  Future<void> _pushPage(
    BuildContext context,
    Widget page, {
    String? name,
  }) async {
    final nav = Navigator.of(context);
    final result = await nav.push<Object?>(
      RightToLeftTransition(page, settings: RouteSettings(name: name)),
    );
    if (!nav.mounted) return;
    // FLOW-17: name, wallet balance and promotion may have changed there.
    if (context.mounted) _MenuRefresh.refresh(context);
    // D-026: Ride History's "Book a ride" goes to booking, not back here.
    if (result == rideHistoryStartBookingResult) {
      nav.pop();
      onStartBooking?.call();
    }
  }

  @override
  Widget build(BuildContext context) => _MenuRefresh(builder: _buildMenu);

  Widget _buildMenu(BuildContext context) {
    void leave(VoidCallback? action) {
      Navigator.of(context).pop();
      action?.call();
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: RiderBlueTop(
        sky: RiderSky.menuPage,
        child: Stack(
          children: [
            // A short menu on a tall screen, and the room under a menu pulled
            // up at its end: white to the bottom edge.
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 200,
              child: ColoredBox(color: Colors.white),
            ),
            SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: MenuCityBody(
                head: _head(context),
                rows: [
                  const SizedBox(height: 12),
                  ..._accountRows(context),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: RiderLook.side,
                    ),
                    child: Text(
                      versionText(appVersion, context.l10n),
                      key: const ValueKey<String>('menu-app-version'),
                      style: moveraFont(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: RiderLook.pageSubtitle,
                      ),
                    ),
                  ),
                  SizedBox(height: RiderPageFrame.end(context, 28)),
                ],
                back: MenuBack(onTap: () => Navigator.of(context).maybePop()),
                // Where to and Later leave the menu and go on on Home.
                field: MenuWhereTo(
                  onWhereTo: () => leave(onStartBooking),
                  onLater: () => leave(onSchedule),
                ),
                children: [
                  const SizedBox(height: 14),
                  _walletCard(context),
                  const SizedBox(height: menuGap),
                  ..._cards(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The rider's name and the round photo or initials, under the arrow.
  Widget _head(BuildContext context) {
    final controller = AppScope.instance.profile;
    final profile = controller.profile;
    final hasPhoto = profile.photoAsset.trim().isNotEmpty;
    final first = profile.name.trim().split(RegExp(r'\s+')).first;
    final greeting = first.isEmpty
        ? controller.displayName()
        : L10n.current.menuHiName(first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The back arrow's room.
        const SizedBox(height: 48),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 1, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: RiderWholeWords(
                  greeting,
                  style: RiderPageTitle.titleStyle.copyWith(fontSize: 26),
                ),
              ),
              const SizedBox(width: 16),
              AccountInitials(
                name: profile.name,
                photoAsset: hasPhoto ? profile.photoAsset : null,
                size: 44,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Wallet with the balance under its title and the wallet picture.
  Widget _walletCard(BuildContext context) {
    return _WalletBalance(
      builder: (context, balance, reload) =>
          _walletTile(context, balance, reload),
    );
  }

  Widget _walletTile(
    BuildContext context,
    Money? balance,
    VoidCallback reload,
  ) {
    // rider-r5-14: the exact balance, never rounded up.
    final amount = balance == null ? null : formatMoney(balance);
    return MenuTap(
      // UI-7: the balance is part of what a screen reader hears.
      label: amount == null
          ? context.l10n.menuWallet
          : context.l10n.menuWalletWithAmount(amount),
      onTap: () async {
        await _pushPage(context, walletAndPaymentsScreen());
        // A top-up in Wallet shows here on the way back.
        reload();
      },
      child: MenuWideCard(
        title: context.l10n.menuWallet,
        below: amount,
        sticker: RiderSticker.wallet,
      ),
    );
  }

  /// The three tiles, Support and the cards two in a row.
  List<Widget> _cards(BuildContext context) => [
    MenuTiles(
      tiles: [
        (
          const ValueKey('menu-ride-history'),
          MenuIcons.history,
          context.l10n.menuRideHistory,
          () => _pushPage(context, rideHistoryScreen()),
        ),
        (
          null,
          MenuIcons.bell,
          context.l10n.menuNotifications,
          () => _pushPage(
            context,
            const NotificationScreen(),
            name: AppRoutes.notifications,
          ),
        ),
        (
          null,
          MenuIcons.pin,
          context.l10n.menuSavedPlaces,
          () => _pushPage(context, SavedPlaces()),
        ),
      ],
    ),
    const SizedBox(height: menuGap),
    MenuTap(
      label: context.l10n.menuSupport,
      hint: context.l10n.menuStartChat,
      onTap: () => _pushPage(context, const SupportHome()),
      child: MenuWideCard(
        title: context.l10n.menuSupport,
        below: context.l10n.menuStartChat,
        blue: true,
        sticker: RiderSticker.carHeadset,
      ),
    ),
    const SizedBox(height: menuGap),
    MenuHalves(cards: _halves(context)),
  ];

  /// Safety and Greener rides (and, in demo builds, four more).
  List<MenuHalf> _halves(BuildContext context) {
    final promotion = AppScope.instance.promotion.active;
    final promoBody = promotion == null
        ? context.l10n.menuPromoBodyNone
        : context.l10n.menuPromoBody(
            '${promotion.percentOff}',
            '${promotion.ridesTotal}',
            '${promotion.ridesLeft}',
          );
    // Audit M2 / QO-3: promotions are hidden until later, and Family,
    // Invite friends and Business are not built: demo builds only.
    final demo = DemoFeatures.on;
    return [
      if (demo)
        MenuHalf(
          title: context.l10n.menuYourPromos,
          body: promoBody,
          sticker: RiderSticker.star,
          isNew: promotion != null,
          onTap: () {
            if (promotion != null) {
              PromotionDetailsSheet.open(context, promotion);
            } else {
              // Audit 2026-11-01: no offer → say so here; it opened the
              // wallet, which is not where offers are.
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    key: const ValueKey('menu-no-promos'),
                    content: Text(context.l10n.menuNoPromosNow),
                  ),
                );
            }
          },
        ),
      MenuHalf(
        title: context.l10n.menuSafetyCheckup,
        body: context.l10n.menuSafetyCheckupBody,
        sticker: RiderSticker.shield,
        onTap: () =>
            _pushPage(context, const SafetyHub(), name: AppRoutes.safety),
      ),
      if (demo)
        MenuHalf(
          title: context.l10n.menuFamily,
          body: context.l10n.menuFamilyBody,
          sticker: RiderSticker.people,
          onTap: () => _pushPage(
            context,
            HelpArticle(
              title: context.l10n.menuFamily,
              body: context.l10n.menuFamilyArticle,
            ),
          ),
        ),
      if (demo)
        MenuHalf(
          title: context.l10n.menuInviteFriends,
          // FLOW-16: no reward exists yet, so the card promises none.
          body: context.l10n.menuInviteFriendsBody,
          sticker: RiderSticker.share,
          onTap: () => _pushPage(context, const ReferAndEarn()),
        ),
      if (demo)
        MenuHalf(
          title: context.l10n.menuBusiness,
          body: context.l10n.menuBusinessBody,
          sticker: RiderSticker.business,
          onTap: () => _pushPage(
            context,
            HelpArticle(
              title: context.l10n.menuBusiness,
              body: context.l10n.menuBusinessArticle,
            ),
          ),
        ),
      MenuHalf(
        title: context.l10n.menuGreener,
        body: context.l10n.menuGreenerBody,
        sticker: RiderSticker.leaf,
        onTap: () => _pushPage(
          context,
          HelpArticle(
            title: context.l10n.menuGreener,
            body: context.l10n.menuGreenerArticle,
            sticker: RiderSticker.leaf,
          ),
        ),
      ),
    ];
  }

  /// Account rows: every one opens a screen that already exists.
  List<Widget> _accountRows(BuildContext context) {
    final profile = AppScope.instance.profile;
    final security = AppScope.instance.accountSecurity;
    final rows = <(String, String, String, VoidCallback)>[
      (
        AppAssets.solarUserRounded,
        context.l10n.accountPersonalInfo,
        context.l10n.accountPersonalInfoBody,
        () => _pushPage(
          context,
          PersonalInfoPage(controller: profile, securityController: security),
        ),
      ),
      (
        AppAssets.solarGlobal,
        context.l10n.language,
        // Q48: "FR · Français"; the rider's choice wins over the zone.
        AppScope.instance.language.language.label,
        () => unawaited(pickAppLanguage(context, profile: profile)),
      ),
      if (security.built)
        (
          AppAssets.solarShieldCheck,
          context.l10n.accountSecurity,
          context.l10n.accountSecurityBody,
          () => _pushPage(context, SecurityPage(securityController: security)),
        ),
      (
        AppAssets.solarLock,
        context.l10n.accountPrivacy,
        context.l10n.accountPrivacyBody,
        () => _pushPage(context, PrivacyPage(controller: profile)),
      ),
      (
        AppAssets.solarDocument,
        context.l10n.accountTerms,
        context.l10n.accountTermsBody,
        () => _pushPage(context, const AccountLegalPage(kind: 'terms')),
      ),
      (
        AppAssets.solarInfoCircle,
        context.l10n.accountPrivacyNotice,
        context.l10n.accountPrivacyNoticeBody,
        () => _pushPage(context, const AccountLegalPage(kind: 'privacy')),
      ),
      (
        AppAssets.solarBuildings,
        context.l10n.menuAboutMovera,
        context.l10n.menuAboutBody,
        () => _pushPage(
          context,
          HelpArticle(
            title: context.l10n.menuAboutMovera,
            body: context.l10n.menuAboutArticle,
            subtitle: context.l10n.menuAboutBody,
            sticker: RiderSticker.company,
          ),
        ),
      ),
      (
        AppAssets.solarLogout2,
        context.l10n.accountSignOut,
        context.l10n.accountSignOutBody,
        () => unawaited(confirmAndSignOut(context)),
      ),
    ];
    return [
      for (final (i, row) in rows.indexed) ...[
        // Face ID / fingerprint, above Privacy: hidden without it here.
        if (row.$1 == AppAssets.solarLock)
          BiometricSettingRow(
            line: (drawing, title, toggle) => RiderThinRow(
              icon: SizedBox.square(dimension: 25, child: drawing),
              title: title,
              trailing: toggle,
            ),
          ),
        MenuRow(
          icon: row.$1,
          title: row.$2,
          heard: row.$3,
          // "English"; the screen reader hears "EN · English".
          value: row.$1 == AppAssets.solarGlobal
              ? AppScope.instance.language.language.name
              : null,
          onTap: row.$4,
          last: i == rows.length - 1,
        ),
      ],
    ];
  }
}

/// Rebuilds the menu when the rider's profile or promotion changes, and
/// after any page opened from it closes (FLOW-17): the header, the wallet
/// balance and the promotion card used to keep what they first read.
class _MenuRefresh extends StatefulWidget {
  const _MenuRefresh({required this.builder});

  final WidgetBuilder builder;

  static void refresh(BuildContext context) =>
      context.findAncestorStateOfType<_MenuRefreshState>()?.refresh();

  @override
  State<_MenuRefresh> createState() => _MenuRefreshState();
}

class _MenuRefreshState extends State<_MenuRefresh> {
  late final Listenable _sources = Listenable.merge([
    AppScope.instance.profile,
    AppScope.instance.promotion,
  ]);

  @override
  void initState() {
    super.initState();
    _sources.addListener(refresh);
  }

  @override
  void dispose() {
    _sources.removeListener(refresh);
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Builder(builder: widget.builder);
}

/// UI-14: loads the wallet balance once per menu, not on every rebuild, and
/// again only when asked (back from Wallet).
class _WalletBalance extends StatefulWidget {
  const _WalletBalance({required this.builder});

  final Widget Function(
    BuildContext context,
    Money? balance,
    VoidCallback reload,
  )
  builder;

  @override
  State<_WalletBalance> createState() => _WalletBalanceState();
}

class _WalletBalanceState extends State<_WalletBalance> {
  late Future<Money> _balance = _load();

  /// Q8: the balance of the zone the rider is in (one per currency).
  Future<Money> _load() async {
    final zone = await currentRiderZone();
    final wallet = AppScope.instance.walletController.forCurrency(
      zone.currency,
    );
    // P3 (v0.18.228 debtWallet.shownBalance): the shown balance, as the Wallet tab.
    return (await wallet.loadShown()).balance;
  }

  void _reload() {
    if (!mounted) return;
    // UI-12: the callback must not return the Future (setState asserts).
    final next = _load();
    setState(() {
      _balance = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Money>(
      future: _balance,
      builder: (context, snapshot) =>
          widget.builder(context, snapshot.data, _reload),
    );
  }
}

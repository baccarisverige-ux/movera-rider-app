import 'dart:async';

import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';

import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:movera_rider/shared/widgets/movera_calendar_sheet.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/domain/support_step.dart';

export 'package:movera_rider/features/support/domain/support_step.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
part 'support_help_pages.dart';
part 'support_look.dart';
part 'support_message_form.dart';
part 'support_ride_help.dart';
part 'support_select_ride.dart';
part 'support_topic_lines.dart';
part 'support_widgets.dart';

/// Loads the rides Support can be asked about.
typedef SupportRidesLoader = Future<List<SupportRide>> Function();

class SupportHome extends StatelessWidget {
  const SupportHome({super.key, this.loadRides, this.contact});

  /// Defaults to the rider's ride history (FLOW-8).
  final SupportRidesLoader? loadRides;

  /// Defaults to the support address this build was given, if any.
  final SupportContact? contact;

  static const Color ink = RiderLook.ink;
  static const Color muted = Color(0xFF5C656C);
  static const Color line = RiderLook.line;
  static const Color accent = RiderLook.blueText;
  static const Color cta = RiderLook.ink;
  static const Color soft = RiderLook.card;
  static const Color accentSoft = RiderLook.blueFill;

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) {
    return moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static Future<List<SupportRide>> rides() =>
      AppScope.instance.support.loadRides();

  @override
  Widget build(BuildContext context) {
    SupportPages.mark(context);
    final support = contact ?? const SupportContact();
    final l = context.l10n;
    final help = AppScope.instance.content.help;
    void open(Widget page) => guardedPush(context, RightToLeftTransition(page));
    return RiderFixedTopPage(
      title: l.supportHelp,
      close: true,
      backLabel: l.close,
      onBack: () => Navigator.pop(context),
      // 3B job 5: the pill has the whole free width, on the right.
      trailing: _LookPill(
        label: l.supportMessages,
        white: true,
        onTap: () => open(const SupportMessages()),
      ),
      child: ListView(
        padding: EdgeInsets.only(
          top: RiderFixedTopPage.over(context) + 12,
          bottom: RiderPageFrame.end(context),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.supportWhatHelp,
                    style: RiderPageHead.subtitleStyle,
                  ),
                ),
                const _TeamAvatars(),
              ],
            ),
          ),
          // v0.10.0: the Help text published from Content.
          if (help != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    help.title,
                    key: const Key('content-help-title'),
                    style: RiderRow.titleStyle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    help.textIn(L10n.code),
                    key: const Key('content-help-text'),
                    style: RiderTextCard.bodyStyle,
                  ),
                ],
              ),
            ),
          RiderGroupHeading(
            l.supportSelectARide,
            strong: true,
            top: 8,
            trailing: MoveraHitArea(
              label: l.supportViewAllRides,
              onTap: () => open(SelectSupportRide(loadRides: loadRides)),
              child: ExcludeSemantics(
                child: Text(
                  l.supportViewAll,
                  style: moveraFont(
                    fontSize: 40 / 3,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                    color: RiderLook.blueText,
                  ),
                ),
              ),
            ),
          ),
          _SupportRides(
            load: loadRides ?? rides,
            note: _lookNote,
            builder: (context, all) {
              final recent = all.take(3).toList();
              if (recent.isEmpty) {
                return _lookNote(
                  RiderSticker.carHeadset.asset,
                  l.supportNoRidesToReview,
                  l.supportRidesAppearHere,
                );
              }
              return Column(
                children: [
                  for (final (i, ride) in recent.indexed) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _LookRideCard(
                      ride: ride,
                      onTap: () => open(SelectIssue(ride: ride)),
                    ),
                  ],
                ],
              );
            },
          ),
          RiderGroupHeading(l.supportBrowseTopics, strong: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 20 / 3,
              children: [
                _LookPill(
                  label: l.rides,
                  onTap: () => open(SelectSupportRide(loadRides: loadRides)),
                ),
                _LookPill(
                  label: l.payments,
                  onTap: () => open(
                    HelpArticle(
                      title: l.supportPaymentsTitle,
                      body: l.supportPaymentsBody,
                    ),
                  ),
                ),
                _LookPill(
                  label: l.navAccount,
                  onTap: () => open(
                    HelpArticle(
                      title: l.supportAccountTitle,
                      body: l.supportAccountBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // A1 live fix (owner "Both"): the admin topics on Help's first
          // screen, below the chips; nothing removed, no second "Other".
          const SizedBox(height: 6),
          SupportTopicLines(
            otherWhenFailed: true,
            cards: true,
            loadRides: loadRides,
          ),
          RiderGroupHeading(l.supportSomethingElse, strong: true, top: 24),
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.helpChat,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportMessaging,
                onTap: () => open(const HowCanWeHelp()),
              ),
              RiderLineRow(
                icon: RiderLineIcon.helpBook,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportBrowseArticles,
                onTap: () => open(const HelpArticles()),
              ),
              if (support.available)
                RiderLineRow(
                  icon: RiderLineIcon.helpMail,
                  side: 20,
                  weight: FontWeight.w500,
                  title: l.supportEmail,
                  onTap: () async {
                    final opened = await support.openEmail(
                      subject: l.supportEmailSubject,
                    );
                    if (!opened && context.mounted) {
                      MoveraToast.show(
                        context,
                        context.l10n.supportNoMailApp(support.email),
                      );
                    }
                  },
                ),
              RiderLineRow(
                icon: RiderLineIcon.helpChat,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportCases,
                onTap: () => open(const SupportMessages()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

RightToLeftTransition<void> _step(Widget page) =>
    RightToLeftTransition<void>(page, settings: supportStep);

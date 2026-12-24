import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// A white page whose top stays in place (owner, 2026-12-24: Account and
/// Help): light blue up to the iPhone's edge with the back button and the
/// title in the middle, a thin line and a soft shadow. The page slides
/// under it.
///
/// [child] is a list that starts below the top: give it
/// `EdgeInsets.only(top: RiderFixedTopPage.over(context))`.
class RiderFixedTopPage extends StatelessWidget {
  const RiderFixedTopPage({
    super.key,
    required this.title,
    required this.backLabel,
    required this.onBack,
    required this.child,
    this.close = false,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final String backLabel;
  final VoidCallback onBack;

  /// An X in place of the arrow.
  final bool close;
  final bool showBack;

  /// At the right of the title (Messages).
  final Widget? trailing;
  final Widget child;

  static const height = 60.0;

  static const lineColor = RiderLook.fieldFrame;

  /// The height of the top, with the phone's own bar.
  static double over(BuildContext context) =>
      MediaQuery.paddingOf(context).top + height;

  static final titleStyle = moveraFont(
    fontSize: 58 / 3,
    height: 76 / 58,
    fontWeight: FontWeight.w500,
    letterSpacing: -1 / 3,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            container: true,
            explicitChildNodes: true,
            sortKey: const OrdinalSortKey(1),
            child: child,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Heard first, though it is painted over the page.
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(0),
              child: _top(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _top(BuildContext context) {
    final whole = over(context);
    return Container(
      height: whole,
      padding: EdgeInsets.only(top: whole - height),
      decoration: BoxDecoration(
        gradient: RiderSky.fixed(whole),
        border: const Border(bottom: BorderSide(color: lineColor)),
        boxShadow: const [
          BoxShadow(
            color: RiderLook.cardShadow,
            blurRadius: 34 / 3,
            offset: Offset(0, 14 / 3),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        // One line high: its text is held at 2.0.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 2,
          child: NavigationToolbar(
            middleSpacing: 6,
            leading: showBack
                ? Align(
                    widthFactor: 1,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 2),
                      child: Tooltip(
                        message: backLabel,
                        excludeFromSemantics: true,
                        child: IconButton(
                          onPressed: onBack,
                          icon: Semantics(
                            label: backLabel,
                            child: close
                                ? const RiderCloseMark()
                                : const RiderBackMark(),
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
            middle: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, maxLines: 1, style: titleStyle),
              ),
            ),
            trailing: trailing == null
                ? null
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .42,
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: trailing),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The thin black line icons of the white rows.
enum RiderLineIcon {
  user,
  lock,
  globe('global'),
  shieldCheck('shield_check'),
  chat('chat_round_line'),
  document('document_text'),
  info('info_circle'),
  signOut('logout_2'),
  bin('trash_bin_minimalistic'),
  helpRide('help_ride'),
  helpApp('help_app'),
  helpBag('help_bag'),
  helpCard('help_card'),
  helpPaper('help_paper'),
  helpShield('help_shield'),
  helpChat('help_chat'),
  helpBook('help_book'),
  helpMail('help_mail');

  const RiderLineIcon([this._file]);

  final String? _file;

  String get asset => riderLookAsset('line_${_file ?? name}');
}

/// A white row: a thin line icon, the words, a grey value, the arrow and a
/// thin line under it. It grows with large text; nothing is cut.
class RiderLineRow extends StatelessWidget {
  const RiderLineRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.heard,
    this.onTap,
    this.last = false,
    this.side = RiderLook.side,
    this.weight = FontWeight.w400,
  });

  final RiderLineIcon icon;
  final String title;

  /// Shown under the title.
  final String? subtitle;
  final String? value;

  /// Only said by a screen reader, after the title.
  final String? heard;
  final VoidCallback? onTap;

  /// Without the line under it.
  final bool last;
  final double side;
  final FontWeight weight;

  static const line = RiderLook.line;
  static const _icon = 74 / 3;

  @override
  Widget build(BuildContext context) {
    final titleStyle = moveraFont(
      fontSize: 16,
      fontWeight: weight,
      letterSpacing: -.2,
      color: RiderLook.ink,
    );
    final below = subtitle, end = value, said = heard;
    final row = InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: last ? null : const Border(bottom: BorderSide(color: line)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 166 / 3),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SvgPicture.asset(
                    icon.asset,
                    width: _icon,
                    height: _icon,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 46 / 3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (end == null)
                          RiderWholeWords(title, style: titleStyle)
                        else
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                                Text(title, style: titleStyle),
                                Text(end, style: RiderRow.valueStyle),
                              ],
                            ),
                          ),
                        if (below != null)
                          Text(below, style: RiderRow.subtitleStyle),
                      ],
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 12),
                    const RiderChevron(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (said == null) {
      return onTap == null ? row : Semantics(button: true, child: row);
    }
    return Semantics(
      button: onTap != null,
      label: '$title\n$said',
      onTap: onTap,
      child: ExcludeSemantics(child: row),
    );
  }
}

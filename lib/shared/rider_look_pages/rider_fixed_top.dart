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
    this.backKey,
    this.close = false,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final String backLabel;
  final VoidCallback onBack;
  final Key? backKey;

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
                          key: backKey,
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
  nameTag('user_id'),
  gender('users_group_rounded'),
  phone,
  mail('letter'),
  bell,
  apps('widget'),
  receipt('bill_list'),
  pin('map_point'),
  pinCode('password_minimalistic_input'),
  people('users_group_two_rounded'),
  share,
  bulb('lightbulb'),
  book('book_2'),
  wallet('wallet_money'),
  offers('star'),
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

/// The one grey card at the top of a page: the page's drawing and its line.
class RiderTopCard extends StatelessWidget {
  const RiderTopCard({
    super.key,
    required this.sticker,
    required this.text,
    this.small = false,
  });

  final RiderSticker sticker;
  final String text;

  /// Running text (Greener rides), not a line about the page.
  final bool small;

  /// The room between the fixed top and this card.
  static const over = 23.0;

  static const _sticker = 50.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: RiderGreyCard(
      margin: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 220 / 3),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 44 / 3,
            vertical: 28 / 3,
          ),
          child: Row(
            children: [
              RiderStickerIcon(sticker, size: _sticker),
              const SizedBox(width: 16),
              Expanded(
                child: RiderWholeWords(
                  text,
                  style: moveraFont(
                    fontSize: small ? 41 / 3 : 15,
                    height: small ? 62 / 41 : 62 / 45,
                    fontWeight: small ? FontWeight.w400 : FontWeight.w500,
                    letterSpacing: small ? 0 : -.5 / 3,
                    color: RiderLook.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The black words over a group of white rows ("Safety preferences").
class RiderSectionTitle extends StatelessWidget {
  const RiderSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 56 / 3, 20, 2),
    child: Text(
      text,
      style: RiderGroupHeading.style.copyWith(
        fontSize: 46 / 3,
        fontWeight: FontWeight.w600,
        color: RiderLook.ink,
      ),
    ),
  );
}

/// Running text on the white page, with a bold line over it when [title] is
/// given and a thin line under it unless it is the [last].
class RiderTextPart extends StatelessWidget {
  const RiderTextPart(this.text, {super.key, this.title, this.last = false});

  final String text;
  final String? title;
  final bool last;

  static final _titleStyle = moveraFont(
    fontSize: 47 / 3,
    height: 62 / 47,
    fontWeight: FontWeight.w600,
    letterSpacing: -.2,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final head = title;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 38 / 3),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: RiderLook.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (head != null) ...[
            Semantics(
              header: true,
              child: RiderWholeWords(head, style: _titleStyle),
            ),
            const SizedBox(height: 8 / 3),
          ],
          Text(text, style: RiderTextCard.bodyStyle),
        ],
      ),
    );
  }
}

/// A white row: a thin line icon (or a small drawing), the words, a grey
/// value, the arrow and a thin line under it. It grows with large text;
/// nothing is cut.
class RiderLineRow extends StatelessWidget {
  const RiderLineRow({
    super.key,
    this.icon,
    this.sticker,
    this.drawing,
    this.iconKey,
    this.title = '',
    this.subtitle,
    this.words,
    this.value,
    this.heard,
    this.trailing,
    this.tools = false,
    this.onTap,
    this.last = false,
    this.fine = false,
    this.side = RiderLook.side,
    this.weight = FontWeight.w400,
  });

  final RiderLineIcon? icon;

  /// In place of [icon], where the approved picture keeps the drawing
  /// (Saved Places).
  final RiderSticker? sticker;

  /// In place of [icon], one the page draws itself, 74 / 3 points wide.
  final Widget? drawing;
  final Key? iconKey;
  final String title;

  /// Shown under the title.
  final String? subtitle;

  /// In place of [title] and [subtitle]: lines the page builds itself.
  final List<Widget>? words;
  final String? value;

  /// Only said by a screen reader, after the title.
  final String? heard;

  /// In place of the arrow: a switch, or buttons ([tools]).
  final Widget? trailing;

  /// [trailing] is a pair of 44 point buttons; the last drawing stands at
  /// the end of the line, not the button's edge.
  final bool tools;
  final VoidCallback? onTap;

  /// Without the line under it.
  final bool last;

  /// A row of the white cards of Account (owner 2027-01-02): 54 high, and a
  /// thin light line that starts under the words and goes to the card's
  /// edge.
  final bool fine;
  final double side;
  final FontWeight weight;

  static const line = RiderLook.line;
  static const fineLine = Color(0xFFECEDF1);
  static const _icon = 74 / 3;
  static const _gap = 46 / 3;
  static const _fineSide = 15.5, _fineIcon = 24.0, _fineGap = 16.0;
  static final _fineValueStyle = RiderRow.valueStyle.copyWith(
    fontSize: 14.5,
    color: const Color(0xFF6B7280),
  );

  static TextStyle titleStyleOf(FontWeight weight) => moveraFont(
    fontSize: 16,
    fontWeight: weight,
    letterSpacing: -.2,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final titleStyle = fine
        ? titleStyleOf(weight).copyWith(letterSpacing: 0)
        : titleStyleOf(weight);
    final below = subtitle, end = value, said = heard, mark = trailing;
    final sticker = this.sticker;
    final side = fine ? _fineSide : this.side;
    final iconBox = fine ? _fineIcon : _icon, gap = fine ? _fineGap : _gap;
    final row = InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: below != null || words != null
                  ? 62
                  : fine
                  ? 54
                  : 166 / 3,
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                side,
                fine ? 3 : 8,
                tools
                    ? side - 12
                    : fine
                    ? side - 1
                    : side,
                fine ? 3 : 8,
              ),
              child: Row(
                children: [
                  if (drawing case final drawing?)
                    SizedBox.square(dimension: iconBox, child: drawing)
                  else if (sticker != null)
                    RiderSmallMark.sticker(
                      sticker,
                      key: iconKey,
                      box: _icon,
                      size: 92 / 3,
                    )
                  else if (icon case final icon?)
                    SvgPicture.asset(
                      icon.asset,
                      key: iconKey,
                      width: iconBox,
                      height: iconBox,
                      excludeFromSemantics: true,
                    ),
                  SizedBox(width: gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children:
                          words ??
                          [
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
                                    Text(
                                      end,
                                      style: fine
                                          ? _fineValueStyle
                                          : RiderRow.valueStyle,
                                    ),
                                  ],
                                ),
                              ),
                            if (below != null)
                              Text(below, style: RiderRow.subtitleStyle),
                          ],
                    ),
                  ),
                  if (mark != null) ...[
                    SizedBox(width: tools ? 4 : 12),
                    mark,
                  ] else if (onTap != null && words == null) ...[
                    SizedBox(width: fine ? 10 : 12),
                    const RiderChevron(),
                  ],
                ],
              ),
            ),
          ),
          if (!last)
            Positioned(
              left: fine ? side + iconBox + gap : side,
              right: fine ? 0 : side,
              bottom: 0,
              height: fine ? .7 : 1,
              child: ColoredBox(color: fine ? fineLine : line),
            ),
        ],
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

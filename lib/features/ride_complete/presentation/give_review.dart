import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:movera_rider/core/config/dont_match_again.dart';
import 'package:movera_rider/features/ratings/domain/rating_tags.dart';
import 'package:movera_rider/features/driver_profile/application/driver_profile_data.dart';
import 'package:movera_rider/l10n/l10n.dart';

class RideCompletedGiveReview extends StatefulWidget {
  const RideCompletedGiveReview({
    super.key,
    this.onRatingChanged,
    this.onFeedbackChanged,
  });

  final ValueChanged<double>? onRatingChanged;

  /// Contract v0.9.0: the stars with the tags and the comment the rider
  /// added. Called on every change once a star is chosen.
  final ValueChanged<RatingFeedback>? onFeedbackChanged;

  @override
  State<RideCompletedGiveReview> createState() =>
      _RideCompletedGiveReviewState();
}

class _RideCompletedGiveReviewState extends State<RideCompletedGiveReview> {
  // Nothing is rated until the rider rates it; a pre-filled score is the
  // app putting words in their mouth.
  double _rating = 0;
  final Set<String> _tags = <String>{};

  /// Fix job 10 (v0.18.43 §64): only offered at a low rating.
  bool _dontMatch = false;
  final TextEditingController _comment = TextEditingController();

  /// v0.18.155: the short review (zone switch on) and the name choice.
  final TextEditingController _review = TextEditingController();
  bool _showFirstName = true;

  @override
  void dispose() {
    _review.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _rate(double rating) {
    widget.onRatingChanged?.call(rating);
    setState(() {
      _rating = rating;
      if (!DontMatchAgain.current.offeredAt(rating)) _dontMatch = false;
    });
    _report();
  }

  void _report() {
    if (_rating < 1) return;
    widget.onFeedbackChanged?.call(
      RatingFeedback(
        stars: _rating,
        // In the contract's order, so the same choice reads the same.
        tags: [
          for (final tag in RatingTags.aboutDriver)
            if (_tags.contains(tag)) tag,
        ],
        comment: _comment.text,
        dontMatchAgain: _dontMatch && DontMatchAgain.current.offeredAt(_rating),
        review: _reviewsShown ? _review.text : '',
        showFirstName: _showFirstName,
      ),
    );
  }

  void _toggle(String tag) {
    setState(() {
      if (!_tags.remove(tag) && _tags.length < RatingTags.maxPerRating) {
        _tags.add(tag);
      }
    });
    _report();
  }

  /// Low ratings never become a public review (contract minStarsShown 4).
  bool get _reviewsShown =>
      DriverProfileSettings.current.reviews && _rating.round() >= 4;

  static String _valueLabel(BuildContext context, double rating) => rating < 1
      ? context.l10n.ratingNotRated
      : context.l10n.ratingStarsValue(rating.round());

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Divider(color: Colors.transparent, height: 0, thickness: 0.3),
        24.height,
        Center(
          child: TextWidget(
            text: context.l10n.howWasTrip,
            color: RiderLook.ink,
            fontSize: 20,
            fontWeight: fwSemiBold,
          ),
        ),
        1.height,
        // rider-u177: the stars were five unnamed buttons with no value.
        // A screen reader hears one rating slider instead: what it rates,
        // the stars chosen, and swipe up/down to change them.
        Semantics(
          container: true,
          slider: true,
          label: context.l10n.rateYourDriver,
          value: _valueLabel(context, _rating),
          increasedValue: _rating < 5
              ? _valueLabel(context, _rating + 1)
              : null,
          decreasedValue: _rating > 1
              ? _valueLabel(context, _rating - 1)
              : null,
          onIncrease: _rating < 5 ? () => _rate(_rating + 1) : null,
          onDecrease: _rating > 1 ? () => _rate(_rating - 1) : null,
          child: ExcludeSemantics(
            child: Column(
              children: [
                Center(
                  child: TextWidget(
                    text: context.l10n.rateYourDriver,
                    color: RiderLook.muted,
                    fontSize: 14,
                    fontWeight: fwNormal,
                  ),
                ),
                8.height,
                Center(
                  child: _StarsOver(
                    rating: _rating,
                    child: RatingBar.builder(
                      initialRating: _rating,
                      minRating: 1,
                      glow: false,
                      direction: Axis.horizontal,
                      // Q38: whole stars only.
                      allowHalfRating: false,
                      unratedColor: Colors.transparent,
                      itemCount: 5,
                      itemSize: ResSize.h * 37,
                      itemPadding: EdgeInsets.symmetric(
                        horizontal: ResSize.w * 6,
                      ),
                      itemBuilder: (context, i) => Icon(
                        Icons.star_rounded,
                        key: ValueKey('rating-star-${i + 1}'),
                        color: Colors.transparent,
                      ),
                      onRatingUpdate: _rate,
                      updateOnDrag: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Fix job 10 (owner "Never told"): the driver never learns of it.
        if (DontMatchAgain.current.offeredAt(_rating)) ...[
          8.height,
          // Own Material: the card behind has a colour (ListTile ink).
          Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              key: const ValueKey('dont-match-again'),
              value: _dontMatch,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: TextWidget(
                text: context.l10n.dontMatchDriverAgain,
                color: RiderLook.ink,
                fontSize: 14,
                fontWeight: fwNormal,
              ),
              onChanged: (value) {
                setState(() => _dontMatch = value ?? false);
                _report();
              },
            ),
          ),
        ],
        // Tags and a comment only once the rider gave stars: both optional.
        if (_rating >= 1) ...[
          16.height,
          TextWidget(
            text: context.l10n.ratingTagsTitle,
            color: RiderLook.muted,
            fontSize: 13,
            fontWeight: fwNormal,
          ),
          8.height,
          Wrap(
            key: const ValueKey('rating-tags'),
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              // v0.18.155: the phone's own emoji (text, no image file).
              for (final tag in RatingTags.aboutDriver)
                FilterChip(
                  key: ValueKey('rating-tag-$tag'),
                  avatar: Text(
                    complimentEmoji[tag] ?? '',
                    style: const TextStyle(fontSize: 16),
                  ),
                  showCheckmark: false,
                  backgroundColor: Colors.white,
                  selectedColor: Colors.white,
                  side: BorderSide(
                    color: _tags.contains(tag)
                        ? RiderLook.blue
                        : RiderLook.line,
                  ),
                  label: Text(RatingTags.label(context.l10n, tag)),
                  selected: _tags.contains(tag),
                  onSelected: (_) => _toggle(tag),
                ),
            ],
          ),
          if (_reviewsShown) ...[
            12.height,
            TextField(
              keyboardAppearance: MoveraKeyboard.appearance,
              autocorrect: MoveraKeyboard.autocorrect,
              enableSuggestions: MoveraKeyboard.enableSuggestions,
              textInputAction: MoveraKeyboard.action,
              key: const ValueKey('rating-review'),
              controller: _review,
              maxLength: RatingTags.reviewMaxLength,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _report(),
              decoration: InputDecoration(
                labelText: context.l10n.rateReviewLabel,
                helperText: context.l10n.rateReviewHint,
                helperMaxLines: 2,
                filled: true,
                fillColor: Colors.white,
                border: const OutlineInputBorder(),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: RiderLook.fieldFrame),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const ValueKey('rating-show-first-name'),
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.rateShowFirstName),
                subtitle: _showFirstName
                    ? null
                    : Text(context.l10n.rateShowFirstNameOff),
                value: _showFirstName,
                onChanged: (value) {
                  setState(() => _showFirstName = value);
                  _report();
                },
              ),
            ),
          ],
          12.height,
          TextField(
            keyboardAppearance: MoveraKeyboard.appearance,
            autocorrect: MoveraKeyboard.autocorrect,
            enableSuggestions: MoveraKeyboard.enableSuggestions,
            textInputAction: MoveraKeyboard.action,
            key: const ValueKey('rating-comment'),
            controller: _comment,
            maxLength: RatingTags.commentMaxLength,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _report(),
            decoration: InputDecoration(
              labelText: context.l10n.ratingCommentLabel,
              hintText: context.l10n.ratingCommentHint,
              filled: true,
              fillColor: Colors.white,
              border: const OutlineInputBorder(),
              enabledBorder: const OutlineInputBorder(
                borderSide: BorderSide(color: RiderLook.fieldFrame),
              ),
            ),
          ),
        ],
        24.height,
        const Divider(color: Colors.transparent, height: 0, thickness: 0.3),
      ],
    );
  }
}

/// The drawn stars, painted exactly over the bar's own (which stay under
/// them for the taps): yellow once given, else grey.
class _StarsOver extends StatelessWidget {
  const _StarsOver({required this.rating, required this.child});

  final double rating;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = ResSize.h * 37;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: Wrap(
              children: [
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: ResSize.w * 6),
                    child: RiderStickerInRoom(
                      i < rating ? RiderSticker.star : RiderSticker.starOff,
                      room: size,
                      size: size * 1.12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

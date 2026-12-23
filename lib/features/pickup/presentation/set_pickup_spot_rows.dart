part of 'set_pickup_page.dart';

// Owner 2026-12-23 (decisions 231 to 237, picture
// set-pickup-open-final-2026-12-23.png): what the sheet shows when it is
// pulled up, as a quiet list. Grey words left, black values right, no icons
// and no boxes. Payment and trip are only to read here; the rider changes
// them on Choose a ride.

const Color _quietWord = Color(0xFF77777C);
const Color _quietChoice = Color(0xFF55555A);
const double _quietSide = 32;

extension _SetPickupSpotRows on _SetPickupPageState {
  List<Widget> _pulledUpRows() => [
    if (_spots.isEmpty)
      _reveal(0.0, 0.5, const SizedBox(height: 4))
    else
      _reveal(0.0, 0.5, _quietChoices()),
    _reveal(0.15, 0.75, _dropOffRow()),
    _reveal(0.25, 0.85, _quietBagsRow()),
    _reveal(0.4, 1.0, _quietPayRow()),
    _reveal(
      0.4,
      1.0,
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: RideProfileChip.enabled()
            ? MergeSemantics(
                child: _quietRow(
                  key: const ValueKey('set-pickup-trip-row'),
                  word: context.l10n.pickupTripKind,
                  value: RideProfileWord(style: _quietValueStyle),
                ),
              )
            : null,
      ),
    ),
  ];

  TextStyle get _quietValueStyle =>
      _s(15, 20, weight: FontWeight.w500, spacing: .1);

  /// The pickup choices as plain words with thin bars between; the chosen
  /// one is black. More than fit: the line scrolls.
  Widget _quietChoices() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SingleChildScrollView(
        key: const ValueKey('set-pickup-spots'),
        scrollDirection: Axis.horizontal,
        // A word's own side room of 9 stands inside the 32.
        padding: const EdgeInsets.symmetric(horizontal: _quietSide - 9),
        child: Row(
          children: [
            for (final (i, spot) in _spots.indexed) ...[
              if (i > 0)
                const SizedBox(
                  width: 1,
                  height: 14,
                  child: ColoredBox(color: Color(0xFFDDDDDD)),
                ),
              Semantics(
                button: true,
                selected: _selectedSpot?.id == spot.id,
                label: '${spot.title}, ${spot.subtitle}',
                excludeSemantics: true,
                onTap: () => unawaited(_useSpot(spot)),
                child: GestureDetector(
                  key: ValueKey('set-pickup-spot-${spot.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    unawaited(_useSpot(spot));
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: i == 0 ? 9 : 18,
                          right: i == _spots.length - 1 ? 9 : 18,
                        ),
                        child: Text(
                          spot.shortTitle,
                          maxLines: 1,
                          style: _s(
                            14,
                            20,
                            weight: FontWeight.w500,
                            color: _selectedSpot?.id == spot.id
                                ? _spotText
                                : _quietChoice,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(_quietSide, 0, _quietSide, 2),
        child: SizedBox(
          key: ValueKey('set-pickup-spots-line'),
          width: double.infinity,
          height: 1,
          child: ColoredBox(color: Color(0xFFEDEDED)),
        ),
      ),
    ],
  );

  /// One line of the list, 40 high: [word] left, [value] right. A long value
  /// takes more lines; with large text it goes under its word.
  Widget _quietRow({
    required Key key,
    required String word,
    required Widget value,
    double top = 10,
    double bottom = 10,
  }) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeTextFromA;
    final name = Text(word, style: _s(15, 20, color: _quietWord, spacing: .1));
    return Padding(
      key: key,
      padding: EdgeInsets.fromLTRB(_quietSide, top, _quietSide, bottom),
      child: SizedBox(
        width: double.infinity,
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  name,
                  Align(alignment: Alignment.centerRight, child: value),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  name,
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topRight,
                      heightFactor: 1,
                      child: value,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// A value, and under it what else must be known, small and grey.
  Widget _quietValue(String value, {List<Widget> below = const []}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(value, textAlign: TextAlign.right, style: _quietValueStyle),
      ...below,
    ],
  );

  Widget _quietNote(String text, {Key? key}) => Text(
    text,
    key: key,
    textAlign: TextAlign.right,
    style: _s(13, 18, color: _aGrey),
  );

  Widget _dropOffRow() {
    final whole = L10n.place(widget.destinationAddress);
    final street = pickupSpotStreet(whole);
    final via = viaStopsLine(widget.stops);
    return MergeSemantics(
      child: _quietRow(
        key: const ValueKey('set-pickup-destination'),
        word: context.l10n.topBarDropoff,
        value: _quietValue(
          street.isEmpty ? whole : street,
          below: [
            if (via != null)
              _quietNote(via, key: const ValueKey('set-pickup-via-stops')),
          ],
        ),
        // The bags' 44 to touch reaches 2 into the rows around it.
        bottom: 8,
      ),
    );
  }

  Widget _quietBagsRow() {
    final labels = _bagLabels;
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeTextFromA;
    final choices = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 2.0,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 7,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              selected: _bags == i,
              button: true,
              label: context.l10n.bagsLabel(labels[i]),
              excludeSemantics: true,
              child: GestureDetector(
                key: ValueKey('set-pickup-bags-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  // ignore: invalid_use_of_protected_member
                  setState(() => _bags = i);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(
                        minWidth: 46,
                        minHeight: 34,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _bags == i ? _spotText : _spotGrey,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Text(
                        labels[i],
                        textAlign: TextAlign.center,
                        style: _s(
                          14.5,
                          20,
                          weight: FontWeight.w500,
                          color: _bags == i ? Colors.white : _spotText,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final word = Text(
      context.l10n.notesBags,
      style: _s(15, 20, color: _quietWord, spacing: .1),
    );
    return Padding(
      key: const ValueKey('set-pickup-bags-row'),
      padding: const EdgeInsets.symmetric(horizontal: _quietSide),
      child: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const SizedBox(height: 2), word, choices],
            )
          : Row(
              children: [
                word,
                const SizedBox(width: 16),
                Expanded(child: choices),
              ],
            ),
    );
  }

  /// What the rider pays with. Only to read: no arrow and no tap.
  Widget _quietPayRow() {
    final fare = _fare;
    final split = fare.split;
    final cash = _payment.brand == 'cash';
    final detail = split.usesWallet
        ? '${context.l10n.moveraWallet} -${split.walletLabel} · '
              '${split.paidByWallet ? context.l10n.nothingMoreToPay : split.remainderLabel}'
        : cash
        ? ''
        : paymentDetailFor(_payment.brand, _payment.detail).trim();
    return MergeSemantics(
      child: _quietRow(
        key: const ValueKey('set-pickup-pay-row'),
        word: context.l10n.navPayment,
        value: _quietValue(
          paymentNameFor(_payment.brand, _payment.name),
          below: [
            if (detail.isNotEmpty)
              _quietNote(
                detail,
                key: split.usesWallet
                    ? const ValueKey('set-pickup-wallet-part')
                    : null,
              ),
            // Not in the picture (decision 235); a screen reader says it.
            if (cash && !split.usesWallet)
              Semantics(label: context.l10n.payInCarCashOrCard),
            if (fare.discountKr > 0)
              _quietNote(
                fare.promotionPercent == null
                    ? context.l10n.promotion
                    : context.l10n.promotionPercent('${fare.promotionPercent}'),
                key: const ValueKey('set-pickup-promotion'),
              ),
            if (_requoting)
              _quietNote(
                context.l10n.updatingPrice,
                key: const ValueKey('set-pickup-requoting'),
              ),
          ],
        ),
        top: 8,
      ),
    );
  }
}

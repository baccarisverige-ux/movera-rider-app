import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:intl/intl.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// J23b, the customer's cleaning fee page, as approved (owner decision 187,
/// plan/pictures/cleaning-fee-2-2026-12-23.png, Customer): the driver's
/// photos on top, then a white sheet with the fee, the ride, three steps
/// (photos, support's check, the rider's answer by a day) and two buttons:
/// Pay now, or I don't agree. Only these taps send anything (decision 188:
/// never charged by itself).
///
/// Not linked from anywhere until a decision links it (contract 0.18.259 frozen 5e7fd96a).
class CleaningFeePage extends StatefulWidget {
  const CleaningFeePage({
    super.key,
    required this.claimId,
    required this.repository,
    this.ride,
    this.now = DateTime.now,
  });

  final String claimId;
  final CleaningFeeRepository repository;

  /// The ride, for the sentence (not in the claim; see [CleaningFeeRide]).
  final CleaningFeeRide? ride;

  /// The clock (days left, "today").
  final DateTime Function() now;

  @override
  State<CleaningFeePage> createState() => _CleaningFeePageState();
}

class _CleaningFeePageState extends State<CleaningFeePage> {
  // The approved picture's colours.
  static const _ink = Color(0xFF0B0B0C);
  static const _grey = Color(0xFF6B6B70);
  static const _light = Color(0xFF8A8A90);
  static const _green = Color(0xFF1E8E5A);
  static const _line = Color(0xFFDADADF);
  static const _chipBg = Color(0xFFEAF1FF);
  static const _chipInk = Color(0xFF1B54C8);
  static const _red = Color(0xFFC62828);

  /// Photo height and where the white sheet starts (it covers the photo's
  /// last 26 pt), as on the picture.
  static const _heroHeight = 372.0;
  static const _sheetTop = 346.0;

  CleaningFeeClaim? _claim;
  bool _sending = false;

  /// Why the last send did not go through (null = none).
  CleaningFeePayResult? _refused;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    widget.repository.claims().then((all) {
      if (!mounted) return;
      setState(() {
        for (final c in all) {
          if (c.claimId == widget.claimId) _claim = c;
        }
      });
    });
  }

  Future<void> _pay() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _refused = null;
    });
    CleaningFeePayResult r;
    try {
      r = await widget.repository.pay(widget.claimId);
    } catch (_) {
      r = CleaningFeePayResult.failed;
    }
    if (!mounted) return;
    if (r == CleaningFeePayResult.noAnswer) {
      // The answer was lost; the card may be charged. The claim's real
      // state decides: paid, or still to pay (Pay again keeps the key).
      final now = await _readAgain();
      if (!mounted) return;
      if (now?.state == CleaningFeeState.paid) {
        Navigator.of(context).pop(CleaningFeeOutcome.paid);
        return;
      }
      setState(() {
        _sending = false;
        if (now != null) _claim = now;
        _refused = now == null ? CleaningFeePayResult.failed : null;
      });
      return;
    }
    if (r == CleaningFeePayResult.paid) {
      Navigator.of(context).pop(CleaningFeeOutcome.paid);
      return;
    }
    setState(() {
      _sending = false;
      _refused = r;
    });
  }

  /// This claim as the server has it now (null = could not be read).
  Future<CleaningFeeClaim?> _readAgain() async {
    try {
      for (final c in await widget.repository.claims()) {
        if (c.claimId == widget.claimId) return c;
      }
    } catch (error) {
      AppLog.warning('cleaning_fee.read_again', extra: {'error': '$error'});
    }
    return null;
  }

  Future<void> _disagree() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _refused = null;
    });
    var ok = false;
    try {
      ok = await widget.repository.disagree(widget.claimId);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(CleaningFeeOutcome.disagreed);
      return;
    }
    setState(() {
      _sending = false;
      _refused = CleaningFeePayResult.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _claim;
    return Scaffold(
      backgroundColor: Colors.white,
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _heroHeight,
                  child: _photos(c),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: _sheetTop,
                  bottom: 0,
                  child: _sheet(context, c),
                ),
                Positioned(
                  left: 16,
                  top: MediaQuery.paddingOf(context).top + 12,
                  child: _back(context),
                ),
              ],
            ),
    );
  }

  Widget _back(BuildContext context) => Semantics(
    button: true,
    label: MaterialLocalizations.of(context).backButtonTooltip,
    child: GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.arrow_back, size: 22, color: _ink),
      ),
    ),
  );

  Widget _photos(CleaningFeeClaim c) {
    final urls = [for (final p in c.photos) p.url];
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF1F1E1D)),
        PageView.builder(
          key: const ValueKey('cleaning-fee-photos'),
          itemCount: urls.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) => _Photo(
            key: ValueKey('cleaning-fee-photo-${urls[i]}'),
            url: urls[i],
            repository: widget.repository,
          ),
        ),
        // The picture's shade under the status bar.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x77000000), Color(0x00000000)],
                stops: [0, 0.35],
              ),
            ),
          ),
        ),
        if (urls.length > 1)
          Positioned(
            left: 0,
            right: 0,
            top: 322,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < urls.length; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 20 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? Colors.white
                          : const Color(0x88FFFFFF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _sheet(BuildContext context, CleaningFeeClaim c) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = widget.now();
    final ride = c.ride ?? widget.ride;
    String? body;
    if (ride != null) {
      final ended = ride.endedAt.toLocal();
      final time = DateFormat.Hm(locale).format(ended);
      body = DateUtils.isSameDay(ended, now)
          ? l10n.cleaningFeeBodyToday(time, ride.driverFirstName)
          : l10n.cleaningFeeBodyOn(
              DateFormat('d MMMM', locale).format(ended),
              time,
              ride.driverFirstName,
            );
    }
    final answerBy = c.answerBy;
    final left = answerBy == null ? 0 : answerBy.difference(now).inHours;
    final days = left <= 0 ? 0 : (left + 23) ~/ 24;
    final (number, unit) = _split(c.amount);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.cleaningFeeTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: _grey,
                          ),
                        ),
                      ),
                      if (days > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _chipBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            l10n.cleaningFeeDaysLeft(days),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _chipInk,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        number,
                        style: const TextStyle(
                          fontSize: 52,
                          height: 60 / 52,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -2,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        unit,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          color: _grey,
                        ),
                      ),
                    ],
                  ),
                  if (body != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      body,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 23 / 16,
                        letterSpacing: -0.1,
                        color: _grey,
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  _step(
                    l10n.cleaningFeePhotos,
                    done: c.photos.isNotEmpty,
                    line: true,
                  ),
                  _step(
                    l10n.cleaningFeeChecked,
                    done: c.supportChecked,
                    line: true,
                  ),
                  _step(
                    l10n.cleaningFeeYourAnswer,
                    done: false,
                    line: false,
                    trailing: answerBy == null
                        ? null
                        : l10n.cleaningFeeUntil(
                            DateFormat(
                              'd MMMM',
                              locale,
                            ).format(answerBy.toLocal()),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (_refused case final r?)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
              child: Text(
                _refusalWords(l10n, r),
                key: const ValueKey('cleaning-fee-failed'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: _red),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ButtonMinHeight(
              height: 58,
              child: FilledButton(
                key: const ValueKey('cleaning-fee-pay'),
                onPressed: _sending || !c.payable ? null : _pay,
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  disabledBackgroundColor: _ink.withValues(alpha: 0.6),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: moveraFontFamily,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(l10n.cleaningFeePay(_whole(c.amount))),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: ButtonMinHeight(
              height: 44,
              child: TextButton(
                key: const ValueKey('cleaning-fee-disagree'),
                onPressed: _sending || !c.disagreeableAt(widget.now())
                    ? null
                    : _disagree,
                style: TextButton.styleFrom(
                  foregroundColor: _ink,
                  disabledForegroundColor: _ink.withValues(alpha: 0.5),
                  textStyle: const TextStyle(
                    fontFamily: moveraFontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(l10n.cleaningFeeDisagree),
              ),
            ),
          ),
          SizedBox(height: bottom + 10),
        ],
      ),
    );
  }

  /// DRAFT words for each refusal (not in the picture: a question for the
  /// owner).
  static String _refusalWords(AppLocalizations l10n, CleaningFeePayResult r) =>
      switch (r) {
        CleaningFeePayResult.chargingOff => l10n.cleaningFeeChargingOff,
        CleaningFeePayResult.noCard => l10n.cleaningFeeNoCard,
        CleaningFeePayResult.settled => l10n.cleaningFeeSettled,
        CleaningFeePayResult.declined => l10n.cleaningFeeDeclined,
        CleaningFeePayResult.actionRequired => l10n.cleaningFeeBankCheck,
        CleaningFeePayResult.paid ||
        CleaningFeePayResult.failed ||
        CleaningFeePayResult.noAnswer => l10n.cleaningFeeSendFailed,
      };

  Widget _step(
    String label, {
    required bool done,
    required bool line,
    String? trailing,
  }) => SizedBox(
    height: 38,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        if (line)
          const Positioned(
            left: 10,
            top: 28,
            child: SizedBox(
              width: 2,
              height: 22,
              child: ColoredBox(color: _line),
            ),
          ),
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? _green : Colors.white,
                border: done ? null : Border.all(color: _ink, width: 2),
              ),
              child: done
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: _ink,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing,
                style: const TextStyle(fontSize: 14, color: _light),
              ),
          ],
        ),
      ],
    ),
  );

  /// The amount as on the picture: a whole amount without decimals ("600",
  /// "kr"), any other amount with them ("45,50", "€").
  static (String, String) _split(Money m) {
    final text = _whole(m);
    final symbol = currencySymbol(m.currency);
    final number = text.endsWith(' $symbol')
        ? text.substring(0, text.length - symbol.length - 1)
        : text;
    return (number, symbol);
  }

  static String _whole(Money m) => formatMoneyOnConfirmButton(m);
}

/// One claim photo, read with the rider's sign-in (0.18.259), shown from
/// memory; the dark seat colour while it loads or when it cannot be read.
class _Photo extends StatefulWidget {
  const _Photo({super.key, required this.url, required this.repository});

  final String url;
  final CleaningFeeRepository repository;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    widget.repository.photoBytes(widget.url).then((b) {
      if (mounted && b != null) {
        setState(() => _bytes = Uint8List.fromList(b));
      }
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final b = _bytes;
    if (b == null) return const ColoredBox(color: Color(0xFF1F1E1D));
    return Image.memory(
      b,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1F1E1D)),
    );
  }
}

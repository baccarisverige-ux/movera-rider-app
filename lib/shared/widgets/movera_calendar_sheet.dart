import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// The app's one calendar sheet: "Select date", the chosen day in words, the
/// month and Cancel / Done. Booking a ride for later chooses one day in it
/// (select_date_time.dart), Select a ride one day or a period
/// ([chooseDays], owner 2026-12-25 "Calender must fit with design style").
class MoveraCalendarSheet extends StatelessWidget {
  const MoveraCalendarSheet({
    super.key,
    required this.words,
    required this.calendar,
    required this.onCancel,
    required this.onDone,
  });

  /// The chosen day or days, at the right of the title.
  final String words;
  final Widget calendar;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  static const calendarHeight = 305.0;

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) =>
      MoveraSheet.show<T>(
        context: context,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.28),
        builder: builder,
      );

  /// One day or a period, none after [last]. Null: Cancel.
  static Future<DateTimeRange?> chooseDays(
    BuildContext context, {
    required DateTime first,
    required DateTime last,
    DateTimeRange? chosen,
  }) => show<DateTimeRange>(
    context,
    (sheet) => _DaysSheet(first: first, last: last, chosen: chosen),
  );

  /// "21 Dec", "18 – 21 Dec", "28 Nov – 3 Dec"; the year when it is not
  /// [today]'s, or always when [today] is null.
  static String daysWords(DateTimeRange days, {DateTime? today}) {
    final (from, to) = (days.start, days.end);
    final year = today != null && from.year == today.year ? '' : ' yyyy';
    final last = to.year == today?.year ? 'd MMM' : 'd MMM yyyy';
    if (DateUtils.isSameDay(from, to)) return L10n.formatDate(to, last);
    final first = DateUtils.isSameMonth(from, to)
        ? 'd'
        : from.year == to.year
        ? 'd MMM'
        : 'd MMM$year';
    return '${L10n.formatDate(from, first)} – ${L10n.formatDate(to, last)}';
  }

  static TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = RiderLook.ink,
  }) => moveraFont(fontSize: size, fontWeight: weight, color: color);

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: riderSheetGround().copyWith(
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: RiderLook.handle,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 13),
          // A small phone with large text scrolls; the buttons stay.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          context.l10n.selectDate,
                          style: _style(16, weight: FontWeight.w600),
                        ),
                        Text(words, style: _style(11, color: RiderPlain.words)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: calendarHeight,
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        colorScheme: const ColorScheme.light(
                          primary: RiderLook.ink,
                          onPrimary: Colors.white,
                          surface: Colors.white,
                          onSurface: RiderLook.ink,
                        ),
                        datePickerTheme: const DatePickerThemeData(
                          backgroundColor: Colors.white,
                          headerBackgroundColor: Colors.white,
                          headerForegroundColor: RiderLook.ink,
                          surfaceTintColor: Colors.transparent,
                        ),
                      ),
                      child: calendar,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: MoveraSheetAction(
                  label: context.l10n.cancel,
                  filled: false,
                  onTap: onCancel,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MoveraSheetAction(
                  key: const ValueKey('days-calendar-done'),
                  label: context.l10n.done,
                  filled: true,
                  onTap: onDone,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Cancel (grey) and Done (black) at the foot of a date or time sheet.
class MoveraSheetAction extends StatelessWidget {
  const MoveraSheetAction({
    super.key,
    required this.label,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Material(
      color: filled ? RiderLook.ink : RiderLook.card,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Center(
          child: Text(
            label,
            style: MoveraCalendarSheet._style(
              12,
              weight: FontWeight.w600,
              color: filled ? Colors.white : RiderLook.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

class _DaysSheet extends StatefulWidget {
  const _DaysSheet({required this.first, required this.last, this.chosen});

  final DateTime first;
  final DateTime last;
  final DateTimeRange? chosen;

  @override
  State<_DaysSheet> createState() => _DaysSheetState();
}

class _DaysSheetState extends State<_DaysSheet> {
  late DateTime? _from = widget.chosen?.start;
  late DateTime? _to = widget.chosen?.end;

  DateTimeRange? get _days => switch (_from) {
    final from? => DateTimeRange(start: from, end: _to ?? from),
    null => null,
  };

  /// The first touch is one day; a later day after it makes a period; the
  /// touch after that begins again.
  void _touch(DateTime day) => setState(() {
    final from = _from;
    if (from != null && _to == null && day.isAfter(from)) {
      _to = day;
    } else {
      _from = day;
      _to = null;
    }
  });

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return MoveraCalendarSheet(
      words: days == null ? '' : MoveraCalendarSheet.daysWords(days),
      calendar: MoveraDaysCalendar(
        first: widget.first,
        last: widget.last,
        chosen: days,
        onDay: _touch,
      ),
      onCancel: () => Navigator.pop(context),
      onDone: () => Navigator.pop(context, days),
    );
  }
}

/// One month in the measures of Flutter's own calendar (which cannot show a
/// period), with a grey band over the chosen days.
class MoveraDaysCalendar extends StatefulWidget {
  const MoveraDaysCalendar({
    super.key,
    required this.first,
    required this.last,
    required this.chosen,
    required this.onDay,
  });

  final DateTime first;
  final DateTime last;
  final DateTimeRange? chosen;
  final ValueChanged<DateTime> onDay;

  @override
  State<MoveraDaysCalendar> createState() => _MoveraDaysCalendarState();
}

class _MoveraDaysCalendarState extends State<MoveraDaysCalendar> {
  static const _row = 36.0;
  static const _spot = 28.0;
  static const _grey = Color(0xFFB0B3BA);

  late DateTime _month = DateUtils.dateOnly(
    DateTime(
      (widget.chosen?.end ?? widget.last).year,
      (widget.chosen?.end ?? widget.last).month,
    ),
  );
  bool _years = false;

  DateTime get _firstMonth => DateTime(widget.first.year, widget.first.month);
  DateTime get _lastMonth => DateTime(widget.last.year, widget.last.month);

  void _go(int months) => setState(() {
    _month = DateUtils.addMonthsToMonthDate(_month, months);
  });

  void _year(DateTime day) => setState(() {
    final month = DateTime(day.year, _month.month);
    _month = month.isAfter(_lastMonth)
        ? _lastMonth
        : month.isBefore(_firstMonth)
        ? _firstMonth
        : month;
    _years = false;
  });

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Column(
      children: [
        _head(context),
        Expanded(
          child: _years
              ? YearPicker(
                  firstDate: widget.first,
                  lastDate: widget.last,
                  selectedDate: _month.isBefore(widget.first)
                      ? widget.first
                      : _month,
                  onChanged: _year,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _grid(context),
                ),
        ),
      ],
    ),
  );

  Widget _head(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    Widget arrow(String label, IconData icon, VoidCallback? onTap) =>
        IconButton(
          tooltip: label,
          onPressed: onTap,
          color: RiderLook.muted,
          disabledColor: _grey,
          icon: Icon(icon),
        );
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('days-calendar-month'),
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => setState(() => _years = !_years),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            words.formatMonthYear(_month),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MoveraCalendarSheet._style(
                              14,
                              color: RiderLook.muted,
                            ),
                          ),
                        ),
                        Icon(
                          _years ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                          color: RiderLook.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!_years) ...[
            arrow(
              words.previousMonthTooltip,
              Icons.chevron_left,
              _month.isAfter(_firstMonth) ? () => _go(-1) : null,
            ),
            arrow(
              words.nextMonthTooltip,
              Icons.chevron_right,
              _month.isBefore(_lastMonth) ? () => _go(1) : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _grid(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    final empty = DateUtils.firstDayOffset(_month.year, _month.month, words);
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final weeks = ((empty + count) / 7).ceil();
    return Column(
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: _row,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        words.narrowWeekdays[(words.firstDayOfWeekIndex + i) %
                            7],
                        style: MoveraCalendarSheet._style(14),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        for (var week = 0; week < weeks; week++)
          SizedBox(
            height: _row,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: switch (week * 7 + i - empty + 1) {
                      final day when day < 1 || day > count =>
                        const SizedBox.expand(),
                      final day => _day(
                        words,
                        DateTime(_month.year, _month.month, day),
                        weekStart: i == 0,
                        weekEnd: i == 6,
                      ),
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _day(
    MaterialLocalizations words,
    DateTime day, {
    required bool weekStart,
    required bool weekEnd,
  }) {
    final chosen = widget.chosen;
    final isFrom = chosen != null && DateUtils.isSameDay(day, chosen.start);
    final isTo = chosen != null && DateUtils.isSameDay(day, chosen.end);
    final end = isFrom || isTo;
    final inside =
        chosen != null &&
        !day.isBefore(chosen.start) &&
        !day.isAfter(chosen.end);
    final open = !day.isBefore(widget.first) && !day.isAfter(widget.last);
    const round = Radius.circular(_spot / 2);
    return Semantics(
      container: true,
      button: true,
      enabled: open,
      selected: inside,
      label: words.formatFullDate(day),
      onTap: open ? () => widget.onDay(day) : null,
      child: ExcludeSemantics(
        child: InkResponse(
          key: ValueKey('days-calendar-${day.year}-${day.month}-${day.day}'),
          radius: 22,
          onTap: open ? () => widget.onDay(day) : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (inside && !(isFrom && isTo))
                Row(
                  children: [
                    // The band begins and ends under the black day.
                    Expanded(
                      child: isFrom
                          ? const SizedBox.shrink()
                          : Container(
                              height: _spot,
                              decoration: BoxDecoration(
                                color: RiderLook.card,
                                borderRadius: weekStart
                                    ? const BorderRadius.horizontal(left: round)
                                    : null,
                              ),
                            ),
                    ),
                    Expanded(
                      child: isTo
                          ? const SizedBox.shrink()
                          : Container(
                              height: _spot,
                              decoration: BoxDecoration(
                                color: RiderLook.card,
                                borderRadius: weekEnd
                                    ? const BorderRadius.horizontal(
                                        right: round,
                                      )
                                    : null,
                              ),
                            ),
                    ),
                  ],
                ),
              Container(
                width: _spot,
                height: _spot,
                alignment: Alignment.center,
                decoration: end
                    ? const BoxDecoration(
                        color: RiderLook.ink,
                        shape: BoxShape.circle,
                      )
                    : null,
                child: Text(
                  words.formatDecimal(day.day),
                  style: MoveraCalendarSheet._style(
                    15,
                    weight: end ? FontWeight.w600 : FontWeight.w400,
                    color: end
                        ? Colors.white
                        : open
                        ? RiderLook.ink
                        : _grey,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

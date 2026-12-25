part of 'support.dart';

/// The topics that are about a ride (owner 2026-12-25): the rider chooses the
/// ride first.
const supportRideTopics = {'ride_dispute', 'lost_item', 'payment', 'safety'};

/// One page of rides; the cursor is the [SupportRidesPage.next] before it.
typedef SupportRidesReader = Future<SupportRidesPage> Function(String? cursor);

enum _RideState { all, finished, cancelled }

/// "Select a ride" (approved pictures help-ride-first-1 and
/// help-ride-filter-3): the rides, newest first, by day and by state.
class SelectSupportRide extends StatefulWidget {
  const SelectSupportRide({
    super.key,
    this.loadRides,
    this.readRides,
    this.topic,
    this.today,
  });

  /// All rides at once (tests, Help); before [readRides].
  final SupportRidesLoader? loadRides;

  /// Page by page; defaults to the rider's ride history (FLOW-8).
  final SupportRidesReader? readRides;

  /// The help topic already chosen: a ride then opens its message. Null: the
  /// ride's issues, as before.
  final String? topic;

  /// Tests: the last day of the calendar.
  final DateTime? today;

  @override
  State<SelectSupportRide> createState() => _SelectSupportRideState();
}

class _SelectSupportRideState extends State<SelectSupportRide> {
  /// The pages go by the day a ride was booked, and it is driven some days
  /// later (6 by default): this far past the first chosen day no older page
  /// can hold a ride of those days.
  static const _bookedAhead = Duration(days: 60);

  final List<SupportRide> _rides = [];
  String? _next;

  /// The oldest ride of the page read last.
  DateTime? _reached;
  bool _reading = false;
  bool _failed = false;
  bool _begun = false;

  _RideState _state = _RideState.all;
  DateTimeRange? _days;

  /// The topic of the message is closed (or it was sent without a
  /// conversation to open): this page is done.
  bool _over = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<SupportRidesPage> _page(String? cursor) async {
    final all = widget.loadRides;
    if (all != null) return (rides: await all(), next: null);
    return (widget.readRides ??
        (cursor) =>
            AppScope.instance.support.ridesPage(cursor: cursor))(cursor);
  }

  Future<void> _read() async {
    if (_reading) return;
    setState(() {
      _reading = true;
      _failed = false;
    });
    try {
      final page = await _page(_next).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        final known = {for (final ride in _rides) ?ride.id};
        _rides
          ..addAll(page.rides.where((ride) => !known.contains(ride.id)))
          ..sort((a, b) => b.when.compareTo(a.when));
        // The same cursor again would never end.
        _next = page.next == _next ? null : page.next;
        for (final (i, ride) in page.rides.indexed) {
          if (i == 0 || ride.when.isBefore(_reached!)) _reached = ride.when;
        }
        _begun = true;
        _reading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _failed = true;
      });
    }
  }

  bool _fits(SupportRide ride) {
    final days = _days;
    if (days != null) {
      final day = DateTime(ride.when.year, ride.when.month, ride.when.day);
      if (day.isBefore(days.start) || day.isAfter(days.end)) return false;
    }
    return switch (_state) {
      _RideState.all => true,
      _RideState.finished => !ride.cancelled,
      _RideState.cancelled => ride.cancelled,
    };
  }

  /// Older pages may still hold a ride that fits.
  bool get _more {
    if (_next == null) return false;
    final from = _days?.start, reached = _reached;
    return from == null ||
        reached == null ||
        !reached.isBefore(from.subtract(_bookedAhead));
  }

  Future<void> _chooseDays() async {
    final now = widget.today ?? DateTime.now();
    final days = await MoveraCalendarSheet.chooseDays(
      context,
      first: DateTime(2020),
      last: DateTime(now.year, now.month, now.day),
      chosen: _days,
    );
    if (days != null && mounted) setState(() => _days = days);
  }

  Future<void> _write(SupportRide? ride) async {
    final topic = widget.topic;
    _over = false;
    await guardedPush(
      context,
      _step(
        topic == null && ride != null
            ? SelectIssue(ride: ride)
            : SupportChat(
                ride: ride,
                topic: topic,
                onOver: (over) => _over = over,
              ),
      ),
    );
    // Back to Help, where the topics are; not to a second choice of a ride.
    if (_over && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    SupportPages.mark(context);
    final rides = _rides.where(_fits).toList();
    final none = rides.isEmpty && !_more && !_reading;
    final free =
        widget.topic != null && (widget.topic == 'safety' || _failed || none);
    final list = _begun ? _list(context, rides) : _first(context);
    return RiderFixedTopPage(
      title: context.l10n.supportSelectARide,
      backLabel: context.l10n.back,
      onBack: () => Navigator.pop(context),
      child: free
          ? Column(
              children: [
                Expanded(child: list),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      // Safety, with rides to choose from: a quiet line.
                      child: rides.isNotEmpty
                          ? RiderTextLink(
                              context.l10n.supportWithoutRide,
                              key: const ValueKey('support-without-ride'),
                              onPressed: () => unawaited(_write(null)),
                            )
                          : RiderRoundButton(
                              key: const ValueKey('support-without-ride'),
                              label: context.l10n.supportWithoutRide,
                              kind: RiderButtonKind.grey,
                              height: 50,
                              fontSize: 16,
                              onPressed: () => unawaited(_write(null)),
                            ),
                    ),
                  ),
                ),
              ],
            )
          : list,
    );
  }

  EdgeInsets _room(BuildContext context) => EdgeInsets.fromLTRB(
    16,
    RiderFixedTopPage.over(context) + 12,
    16,
    RiderPageFrame.end(context),
  );

  /// Before the first page is here, or when it cannot be read.
  Widget _first(BuildContext context) => ListView(
    padding: _room(context),
    children: _failed
        ? [
            _EmptyCard(
              drawing: RiderPlainDrawing.warning.asset,
              title: context.l10n.historyLoadFailed,
              subtitle: context.l10n.historyLoadFailedBody,
            ),
            const SizedBox(height: 8),
            _again(context),
          ]
        : [_wait()],
  );

  Widget _wait() => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
  );

  Widget _again(BuildContext context) => Center(
    child: RiderTextLink(
      context.l10n.retry,
      key: const ValueKey('support-rides-retry'),
      onPressed: () => unawaited(_read()),
    ),
  );

  Widget _list(BuildContext context, List<SupportRide> rides) {
    if (_rides.isEmpty && _next == null) {
      return ListView(
        padding: _room(context),
        children: const [_NoRidesCard()],
      );
    }
    final empty = rides.isEmpty && !_more;
    return ListView.builder(
      padding: _room(context).copyWith(left: 0, right: 0),
      itemCount: 1 + rides.length + (_more || empty ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == 0) return _chips(context);
        if (i <= rides.length) {
          final ride = rides[i - 1];
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _LookRideCard(
              key: ValueKey('support-ride-${ride.id ?? i}'),
              ride: ride,
              side: 16,
              arrow: true,
              onTap: () => unawaited(_write(ride)),
            ),
          );
        }
        if (empty) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                context.l10n.supportFilterEmpty,
                key: const ValueKey('support-rides-none'),
                textAlign: TextAlign.center,
                style: SupportLook.text(
                  15,
                  height: 1.4,
                  color: SupportLook.muted,
                ),
              ),
            ),
          );
        }
        if (_failed) {
          return Column(
            children: [
              const SizedBox(height: 16),
              Text(
                context.l10n.historyLoadFailed,
                style: SupportLook.text(14, color: SupportLook.muted),
              ),
              _again(context),
            ],
          );
        }
        // The end is in sight: read on.
        if (!_reading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _more && !_failed) unawaited(_read());
          });
        }
        return _wait();
      },
    );
  }

  Widget _chips(BuildContext context) {
    final l = context.l10n;
    final days = _days;
    final today = widget.today ?? DateTime.now();
    Widget state(_RideState value, String label) => _FilterChip(
      key: ValueKey('support-filter-${value.name}'),
      label: label,
      on: _state == value,
      onTap: () => setState(() => _state = value),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _FilterChip(
            key: const ValueKey('support-filter-date'),
            calendar: true,
            label: days == null
                ? l.date
                : MoveraCalendarSheet.daysWords(days, today: today),
            on: days != null,
            onTap: () => unawaited(_chooseDays()),
            onClear: days == null ? null : () => setState(() => _days = null),
          ),
          state(_RideState.all, l.supportFilterAll),
          state(_RideState.finished, l.supportFilterFinished),
          state(_RideState.cancelled, l.supportFilterCancelled),
        ],
      ),
    );
  }
}

/// A pill 32 pt high in a touch area of 44: grey, or black when it is on.
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.calendar = false,
    this.onClear,
  });

  final String label;
  final bool on;
  final bool calendar;
  final VoidCallback onTap;

  /// The cross at the end.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final ink = on ? Colors.white : RiderLook.ink;
    final clear = onClear;
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            top: 6,
            bottom: 6,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: on ? RiderLook.ink : RiderLook.card,
                shape: const StadiumBorder(),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: true,
                selected: on,
                child: InkWell(
                  onTap: onTap,
                  customBorder: const StadiumBorder(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 44,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        13,
                        12,
                        clear == null ? 13 : 2,
                        12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (calendar) ...[
                            LaterCalendarIcon(size: 16, tint: ink),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            label,
                            style: SupportLook.text(
                              13.7,
                              weight: on ? FontWeight.w600 : FontWeight.w500,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (clear != null)
                Semantics(
                  button: true,
                  label: context.l10n.supportClearDate,
                  child: InkWell(
                    key: const ValueKey('support-filter-date-clear'),
                    onTap: clear,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 34,
                      height: 44,
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

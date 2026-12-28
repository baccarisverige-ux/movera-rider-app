part of 'waiting_for_driver.dart';

/// A waiting message given to the messenger. [first] once it is the one on
/// the screen (it may stand behind another message until then).
class _WaitingAlertUp {
  _WaitingAlertUp(this.kind, this.messenger);
  final String kind;
  final ScaffoldMessengerState messenger;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? bar;
  bool first = false;
  final DateTime since = DateTime.now();

  /// Up too short to be read.
  bool get unread =>
      !first || DateTime.now().difference(since) < const Duration(seconds: 2);
  bool closed = false;

  void close() {
    if (first && !closed && messenger.mounted) bar?.close();
    closed = true;
  }
}

/// The two waiting messages ("The free waiting is over", "The driver may now
/// end the ride as a no-show"): the server sends both in the same second, so
/// they are shown one after the other. A message is shown only while it is
/// true and the rider is looking, and never before or over a safety message.
extension _WaitingAlerts on _WaitingForDriverState {
  static const _order = [alertPaidWaitingStarted, alertNoShowPossible];

  void _pumpWaitingAlerts() {
    if (!mounted) return;
    _alertTimer?.cancel();
    _alertQueue
      ..addAll(_tracking.takeNewAlerts())
      ..removeWhere((kind) => !_tracking.hasWaitingAlert(kind))
      ..sort((a, b) => _order.indexOf(a).compareTo(_order.indexOf(b)));
    var up = _alertUp;
    if (up != null && !up.first && SafetyNotice.isUp) {
      // A safety message took its place in the row: it waits here again.
      _alertQueue.insert(0, up.kind);
      _alertUp = up = null;
    }
    if (up != null) {
      if (_waitingAlertTrue(up.kind)) return;
      // The driver left the moment it came: it waits for the driver's return.
      if (up.unread && _tracking.hasWaitingAlert(up.kind)) {
        _alertQueue.insert(0, up.kind);
      }
      _dropWaitingAlert();
    }
    if (_alertQueue.isEmpty) return;
    // In the background nobody reads it: [_alertResume] comes back here.
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    // "Your driver is here" lies over the place of these messages: they wait
    // until the rider closed it, also when both come with the same news.
    if (_arrivedSheetShowing ||
        !_arrivalAnnounced ||
        SafetyNotice.isUp ||
        (RideCheckController.existing?.blocks(_rideId) ?? false)) {
      _alertTimer = Timer(const Duration(seconds: 1), _pumpWaitingAlerts);
      return;
    }
    final from = _tracking.waitingAlertTrueFrom(_alertQueue.first);
    // The driver is away: the next projection comes back here.
    if (from == null) return;
    final left = from.difference(DateTime.now());
    if (left > Duration.zero) {
      _alertTimer = Timer(left, _pumpWaitingAlerts);
      return;
    }
    _showWaitingAlert(_alertQueue.removeAt(0));
  }

  bool _waitingAlertTrue(String kind) {
    final from = _tracking.waitingAlertTrueFrom(kind);
    return from != null && !from.isAfter(DateTime.now());
  }

  void _showWaitingAlert(String kind) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final up = _alertUp = _WaitingAlertUp(kind, messenger);
    final bar = up.bar = messenger.showSnackBar(
      SnackBar(
        key: ValueKey('waiting-alert-$kind'),
        // Owner 2026-12-25: a small white card with the clock.
        backgroundColor: Colors.white,
        elevation: 6,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 13, 16, 13),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(HereLook.cardRadius)),
        ),
        content: _WaitingAlertText(
          text: waitingAlertText(context.l10n, kind),
          // A touch takes it away, as a swipe does.
          onTap: up.close,
          onFirst: () {
            up.first = true;
            if (!up.closed) return;
            // Dropped while it stood behind another message.
            up.closed = false;
            WidgetsBinding.instance.addPostFrameCallback((_) => up.close());
          },
        ),
      ),
    );
    unawaited(
      bar.closed.then((_) {
        up.closed = true;
        if (!identical(_alertUp, up)) return;
        _alertUp = null;
        _pumpWaitingAlerts();
      }),
    );
  }

  /// Takes the waiting message away (no longer true, or the screen closes).
  void _dropWaitingAlert() {
    final up = _alertUp;
    _alertUp = null;
    if (up == null) return;
    if (!up.first) {
      up.closed = true;
      return;
    }
    // Not while the tree is being taken down.
    WidgetsBinding.instance.addPostFrameCallback((_) => up.close());
  }
}

/// The message's text; says when it comes on the screen.
class _WaitingAlertText extends StatefulWidget {
  const _WaitingAlertText({
    required this.text,
    required this.onFirst,
    required this.onTap,
  });

  final String text;
  final VoidCallback onFirst;
  final VoidCallback onTap;

  @override
  State<_WaitingAlertText> createState() => _WaitingAlertTextState();
}

class _WaitingAlertTextState extends State<_WaitingAlertText> {
  @override
  void initState() {
    super.initState();
    widget.onFirst();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: widget.onTap,
    child: Row(
      children: [
        const SizedBox(
          width: 32,
          child: Center(child: RiderStickerIcon(RiderSticker.clock, size: 28)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            widget.text,
            style: HereLook.text(
              15.5,
              line: 21,
              weight: FontWeight.w500,
              spacing: -.2,
            ),
          ),
        ),
      ],
    ),
  );
}

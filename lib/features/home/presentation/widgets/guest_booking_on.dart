import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';

/// Whether the rider's zone has booking for someone else (its
/// `features.guestBooking`), as Plan your ride asks it; off until known.
/// Read again when the zone's settings change.
class GuestBookingOn extends StatefulWidget {
  const GuestBookingOn({super.key, required this.builder});

  final Widget Function(BuildContext context, bool on) builder;

  @override
  State<GuestBookingOn> createState() => _GuestBookingOnState();
}

class _GuestBookingOnState extends State<GuestBookingOn> {
  bool _on = false;
  Listenable? _changes;

  @override
  void initState() {
    super.initState();
    final Object config = AppScope.instance.riderConfig;
    if (config is Listenable) _changes = config..addListener(_read);
    _read();
  }

  @override
  void dispose() {
    _changes?.removeListener(_read);
    super.dispose();
  }

  Future<void> _read() async {
    bool on;
    try {
      on = guestBookingOn(await AppScope.instance.riderConfig.current());
    } catch (_) {
      return;
    }
    if (mounted && on != _on) setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _on);
}

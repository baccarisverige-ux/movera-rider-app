import 'package:flutter/material.dart';
import 'package:movera_rider/features/history/application/on_demand_history_controller.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/design_system/movera_loader.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

/// Opens the receipt of a past ride straight from the Notification page:
/// the same [TripReceiptScreen] as from the ride's details.
class RideReceiptPage extends StatefulWidget {
  const RideReceiptPage({
    super.key,
    required this.tripId,
    this.ride,
    this.readRide,
    this.source,
  });

  final String tripId;

  /// Null when only the receipt's notice is known: the ride is read first.
  final Reservation? ride;
  final Future<Reservation?> Function(String tripId)? readRide;

  /// The server (tests give their own).
  final TripDetailsSource? source;

  @override
  State<RideReceiptPage> createState() => _RideReceiptPageState();
}

class _RideReceiptPageState extends State<RideReceiptPage> {
  late final _model = TripDetailsModel(
    source: widget.source ?? ApiTripDetailsSource(),
    tripId: widget.tripId,
  );
  late Reservation? _ride = widget.ride;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    await Future.wait([_model.load(), _readRide()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _readRide() async {
    if (_ride != null) return;
    try {
      _ride =
          await (widget.readRide ?? const OnDemandHistoryController().loadRide)(
            widget.tripId,
          );
    } catch (_) {
      // Said below, with Retry.
    }
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ride = _ride;
    if (!_loading && ride != null && _model.receipt != null) {
      return TripReceiptScreen(ride: ride, model: _model);
    }
    return TripPageFrame(
      title: l10n.receiptHeading,
      body: PullEndRoom.middle(
        child: _loading
            ? const MoveraLoader()
            : MoveraEmptyState(
                drawing: RiderPlainDrawing.warning.asset,
                title: l10n.noticeReceiptsLoadFailed,
                // The ride was read and its receipt not: not paid yet.
                message: _model.facts == null
                    ? l10n.walletHistoryLoadFailedBody
                    : l10n.tripInvoiceReceiptNotReady,
                actionLabel: l10n.retry,
                onAction: _load,
              ),
      ),
    );
  }
}

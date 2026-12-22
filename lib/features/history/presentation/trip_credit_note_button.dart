import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/history/application/invoice_download.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Job 4 (owner 2026-12-22, design B): "Download credit note" under
/// "Download invoice", white with a thin line, one for each refund.
class TripCreditNoteButtons extends StatelessWidget {
  const TripCreditNoteButtons({
    super.key,
    required this.source,
    required this.tripId,
    required this.notes,
    this.save,
  });

  final TripDetailsSource source;
  final String tripId;
  final List<TripCreditNote> notes;
  final InvoiceSaver? save;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final note in notes)
        Padding(
          key: ValueKey(note.id),
          padding: const EdgeInsets.only(top: 10),
          child: _CreditNoteButton(
            note: note,
            read: () => source.creditNotePdf(tripId, note.id, L10n.code),
            save: save ?? saveInvoicePdf,
          ),
        ),
    ],
  );
}

class _CreditNoteButton extends StatefulWidget {
  const _CreditNoteButton({
    required this.note,
    required this.read,
    required this.save,
  });

  final TripCreditNote note;
  final Future<List<int>?> Function() read;
  final InvoiceSaver save;

  @override
  State<_CreditNoteButton> createState() => _CreditNoteButtonState();
}

/// One tap = one download (off while it runs), as the invoice button.
class _CreditNoteButtonState extends State<_CreditNoteButton> {
  bool _running = false;
  bool _failed = false;

  Future<void> _download() async {
    if (_running) return;
    setState(() {
      _running = true;
      _failed = false;
    });
    var failed = false;
    try {
      final bytes = await widget.read();
      if (bytes == null || bytes.isEmpty) {
        failed = true;
      } else {
        await widget.save(widget.note.number, bytes);
      }
    } catch (error) {
      AppLog.warning('credit_note.download', extra: {'error': '$error'});
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final note = widget.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          key: ValueKey('trip-credit-note-${note.id}'),
          onPressed: _running ? null : _download,
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: kReservationInk,
            minimumSize: const Size.fromHeight(54),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            side: const BorderSide(color: Color(0xFFC9CED1)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_running)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(Icons.download_rounded, size: 18),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tripCreditNoteDownload,
                      style: reservationText(14.5, weight: FontWeight.w600),
                    ),
                    Text(
                      l10n.tripCreditNoteRefund(
                        formatMoneyFull(note.amount),
                        L10n.formatDate(
                          note.refundedAt,
                          'd MMM y',
                        ).replaceAll(' ', '\u00A0'),
                      ),
                      style: reservationText(13, color: kReservationMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_failed)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              l10n.tripCreditNoteFailed,
              key: ValueKey('trip-credit-note-message-${note.id}'),
              style: reservationText(13, color: const Color(0xFFB3261E)),
            ),
          ),
      ],
    );
  }
}

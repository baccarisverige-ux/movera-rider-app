import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/guest_booking/presentation/guest_rider_sheets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Guest booking R2 (owner 2026-12-06, mockup v8): "For me ⌄" first in the
/// Plan your ride chips row; once a guest rides it turns black, "For Ali ⌄".
/// Shown only when [on] answers true (the zone's features.guestBooking).
class ForMePill extends StatefulWidget {
  const ForMePill({super.key, required this.on, required this.style});

  final Future<bool> on;

  /// The chips' label style (Poppins, the page's scale).
  final TextStyle style;

  @override
  State<ForMePill> createState() => _ForMePillState();
}

class _ForMePillState extends State<ForMePill> {
  static const _ink = RiderLook.ink;
  static const _line = RiderLook.line;
  static const _black = Color(0xFF000000);

  /// Matrix 2026-12-15: the answer of each [ForMePill.on] once known. The
  /// chips row is built again after every search; a new pill waited a
  /// frame for the same answer, so "For me" blinked out for that frame.
  static final Expando<bool> _known = Expando<bool>('ForMePill.on');

  late bool _on = _known[widget.on] ?? false;

  @override
  void initState() {
    super.initState();
    final on = widget.on;
    on.then((value) {
      _known[on] = value;
      if (mounted && value && !_on) setState(() => _on = true);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: GuestRiderDraft.instance,
      builder: (context, _) {
        final guest = GuestRiderDraft.instance.name;
        final l10n = context.l10n;
        final label = guest == null
            ? l10n.guestForMe
            : l10n.guestForName(guest.split(' ').first);
        final fore = guest == null ? _ink : Colors.white;
        void open() => showWhoIsRidingSheet(context);
        return Padding(
          // The gap to Home lives here, so a hidden pill leaves none.
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            key: const ValueKey('guest-pill'),
            button: true,
            label: '$label, ${l10n.guestWhoIsRiding}',
            excludeSemantics: true,
            onTap: open,
            child: InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, maxWidth: 180),
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: guest == null ? Colors.white : _black,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: guest == null ? _line : _black),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // The thin person (APPROVED-plan-your-ride).
                        RiderThinIcon(
                          AppAssets.lineUser,
                          color: guest == null ? RiderThinIcon.ink : fore,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: widget.style.copyWith(color: fore),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(Icons.keyboard_arrow_down, size: 16, color: fore),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

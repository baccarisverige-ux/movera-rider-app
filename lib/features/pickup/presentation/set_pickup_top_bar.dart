part of 'set_pickup_page.dart';

// Rule 25 split (2026-12-23, no behaviour change): the bar with the
// destination at the top, moved out of set_pickup_page.dart unchanged. An
// airport pickup keeps it; other places have the round back button
// (set_pickup_spot_look.dart).
extension _SetPickupTopBar on _SetPickupPageState {
  Widget _topBar() {
    return PointerInterceptor(
      child: Material(
        color: Colors.white,
        elevation: 0,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.only(left: 4, right: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1411181D),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  if (!_held) Navigator.pop(context);
                },
                tooltip: context.l10n.back,
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _SetPickupPageState._ink,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // B4: no trailing country (owner 2026-11-01), as on
                      // Select ride and Finding.
                      L10n.place(widget.destinationAddress),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(16, weight: FontWeight.w500),
                    ),
                    if (viaStopsLine(widget.stops) case final via?)
                      Text(
                        via,
                        key: const ValueKey('set-pickup-via-stops'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _text(12.5, color: _SetPickupPageState._muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

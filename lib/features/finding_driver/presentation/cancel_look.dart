import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// v0.18.186 (contract.json#cancelScreens; owner 2026-11-29 mockups
/// searching-cancel/mockup-v1 "Everything now"): the one black-and-white
/// look of every rider cancel sheet. Title with a grey close button, a grey
/// line under it, reasons as rows (icon box, text, radio), an info note, a
/// black pill and a text button.
abstract final class CancelLook {
  static const ink = Color(0xFF111111);
  static const grey = Color(0xFF6B7075);
  static const line = Color(0xFFEDEEF0);
  static const box = Color(0xFFF4F5F6);
  static const note = Color(0xFFF6F7F8);

  /// Owner 2026-11-29 ("Avboka red colors"): the app's existing red of
  /// cancel actions (reservations, ride details).
  static const danger = Color(0xFFB42318);

  static TextStyle title() => moveraFont(
    fontSize: 21,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.2,
    color: ink,
  );

  static TextStyle sub() =>
      moveraFont(fontSize: 13.5, height: 1.45, color: grey);

  /// The reason's icon (the mockups' icons), by contract reason code.
  static IconData reasonIcon(String code) => switch (code) {
    'pickup_incorrect' => Icons.location_on_outlined,
    'destination_change' => Icons.alt_route_rounded,
    'wait_too_long' => Icons.hourglass_empty_rounded,
    'requested_by_mistake' => Icons.undo_rounded,
    'plans_changed' => Icons.event_outlined,
    'driver_not_suitable' => Icons.person_off_outlined,
    'wrong_ride_option' => Icons.directions_car_outlined,
    _ => Icons.more_horiz_rounded,
  };
}

/// Title, optional subtitle and the grey close button.
class CancelSheetHeader extends StatelessWidget {
  const CancelSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: CancelLook.title()),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: CancelLook.sub()),
              ],
            ],
          ),
        ),
        if (onClose != null)
          IconButton(
            key: const ValueKey('cancel-sheet-close'),
            onPressed: onClose,
            tooltip: context.l10n.close,
            icon: const Icon(
              Icons.cancel_outlined,
              size: 26,
              color: Color(0xFF9AA0A5),
            ),
          ),
      ],
    );
  }
}

/// "Orsak · valfritt" and one row per reason.
class CancelReasonList extends StatelessWidget {
  const CancelReasonList({
    super.key,
    required this.reasons,
    required this.selected,
    required this.onSelect,
    this.showLabel = true,
  });

  /// (code, text) pairs, in order.
  final List<(String, String)> reasons;
  final String? selected;
  final ValueChanged<String> onSelect;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLabel) ...[
          const SizedBox(height: 16),
          Text(
            context.l10n.scReasonOptional.toUpperCase(),
            style: moveraFont(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: const Color(0xFF8A8F94),
            ),
          ),
        ],
        for (final (code, text) in reasons)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: CancelReasonRow(
              code: code,
              text: text,
              on: selected == code,
              onTap: () => onSelect(code),
            ),
          ),
      ],
    );
  }
}

class CancelReasonRow extends StatelessWidget {
  const CancelReasonRow({
    super.key,
    required this.code,
    required this.text,
    required this.on,
    required this.onTap,
  });

  final String code;
  final String text;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: on ? CancelLook.ink : CancelLook.line,
          width: 1.5,
        ),
      ),
      child: InkWell(
        key: ValueKey('cancel-reason-$code'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: CancelLook.box,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  CancelLook.reasonIcon(code),
                  size: 19,
                  color: CancelLook.ink,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  style: moveraFont(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: CancelLook.ink,
                  ),
                ),
              ),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: on ? CancelLook.ink : const Color(0xFFC9CDD1),
                    width: on ? 6 : 1.5,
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

/// The grey info note (fees and rules, always the server's numbers).
class CancelNote extends StatelessWidget {
  const CancelNote({super.key, required this.text, this.noteKey});

  final String text;
  final Key? noteKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: noteKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: CancelLook.note,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: Color(0xFF3C4146),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: moveraFont(
                fontSize: 12.8,
                height: 1.45,
                color: const Color(0xFF3C4146),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The black pill.
class CancelMainButton extends StatelessWidget {
  const CancelMainButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ButtonMinHeight(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: CancelLook.ink,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: Colors.white),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The text button under the pill (with a spinner while busy).
class CancelTextButton extends StatelessWidget {
  const CancelTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busyLabel,
    this.busy = false,
    this.destructive = false,
  });

  /// The cancel action itself: red text (owner 2026-11-29).
  final bool destructive;

  final String label;
  final VoidCallback? onPressed;
  final String? busyLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final style = moveraFont(
      fontSize: 15.5,
      fontWeight: FontWeight.w500,
      color: destructive ? CancelLook.danger : CancelLook.ink,
    );
    return ButtonMinHeight(
      width: double.infinity,
      height: 46,
      child: TextButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: destructive ? CancelLook.danger : CancelLook.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(busyLabel ?? label, style: style),
                ],
              )
            : Text(label, style: style),
      ),
    );
  }
}

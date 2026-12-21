import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The phases of [ConfirmChangeButton], in order.
enum ConfirmChangePhase { idle, shrinking, waiting, success }

/// Mock-up (a) v5: the black "Confirm change" button of the payment list.
/// Press; 400 ms shrink to the centre into a circle; a spinner until the
/// server answers (at least 1.2 s from the press); 550 ms spring open,
/// green, check + "Payment method changed"; one light haptic at the opening
/// moment, no sound; about 1.5 s later [onDone]. Reduced motion: no shrink
/// or spring, same end state. When [onConfirm] throws, the button returns
/// to black "Confirm change" and [onError] gets the error.
///
/// No dependency on any list screen (Layer 2 hosts it elsewhere).
class ConfirmChangeButton extends StatefulWidget {
  const ConfirmChangeButton({
    super.key,
    required this.enabled,
    required this.onConfirm,
    this.onDone,
    this.onError,
    this.onPhase,
  });

  /// False = grey, no tap (the chosen method equals the ride's).
  final bool enabled;
  final Future<void> Function() onConfirm;
  final VoidCallback? onDone;
  final void Function(Object error)? onError;

  /// Every phase change (tests, the host's back button).
  final ValueChanged<ConfirmChangePhase>? onPhase;

  static const Duration shrink = Duration(milliseconds: 400);
  static const Duration minWait = Duration(milliseconds: 1200);
  static const Duration open = Duration(milliseconds: 550);
  static const Duration closeAfter = Duration(milliseconds: 1500);
  static const double height = 52;
  static const Color black = Color(0xFF111111);
  static const Color green = Color(0xFF1E8E3E);
  static const Color disabled = Color(0xFFD6D6D6);

  @override
  State<ConfirmChangeButton> createState() => _ConfirmChangeButtonState();
}

class _ConfirmChangeButtonState extends State<ConfirmChangeButton> {
  ConfirmChangePhase _phase = ConfirmChangePhase.idle;
  Timer? _done;

  void _set(ConfirmChangePhase phase) {
    if (!mounted) return;
    setState(() => _phase = phase);
    widget.onPhase?.call(phase);
  }

  Future<void> _press() async {
    if (_phase != ConfirmChangePhase.idle || !widget.enabled) return;
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _set(ConfirmChangePhase.shrinking);
    final wait = Future<void>.delayed(ConfirmChangeButton.minWait);
    if (!reduced) {
      await Future<void>.delayed(ConfirmChangeButton.shrink);
    }
    _set(ConfirmChangePhase.waiting);
    try {
      await widget.onConfirm();
    } catch (error) {
      _set(ConfirmChangePhase.idle);
      widget.onError?.call(error);
      return;
    }
    await wait;
    if (!mounted) return;
    _set(ConfirmChangePhase.success);
    // The opening moment: one light tap, no sound.
    HapticFeedback.lightImpact();
    _done = Timer(
      ConfirmChangeButton.closeAfter +
          (reduced ? Duration.zero : ConfirmChangeButton.open),
      () {
        if (mounted) widget.onDone?.call();
      },
    );
  }

  @override
  void dispose() {
    _done?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final round =
        _phase == ConfirmChangePhase.shrinking ||
        _phase == ConfirmChangePhase.waiting;
    final success = _phase == ConfirmChangePhase.success;
    final color = success
        ? ConfirmChangeButton.green
        : (widget.enabled || _phase != ConfirmChangePhase.idle)
        ? ConfirmChangeButton.black
        : ConfirmChangeButton.disabled;
    final duration = reduced
        ? Duration.zero
        : success
        ? ConfirmChangeButton.open
        : ConfirmChangeButton.shrink;
    final curve = success ? Curves.easeOutBack : Curves.easeInOut;
    return LayoutBuilder(
      builder: (context, box) {
        final full = box.maxWidth.isFinite ? box.maxWidth : 320.0;
        final width = round && !reduced ? ConfirmChangeButton.height : full;
        return SizedBox(
          height: ConfirmChangeButton.height,
          width: full,
          child: Center(
            child: Semantics(
              button: true,
              enabled: widget.enabled,
              child: GestureDetector(
                key: const ValueKey('confirm-change-button'),
                behavior: HitTestBehavior.opaque,
                onTap: _press,
                child: AnimatedContainer(
                  key: const ValueKey('confirm-change-shape'),
                  duration: duration,
                  curve: curve,
                  width: width,
                  height: ConfirmChangeButton.height,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(
                      round ? ConfirmChangeButton.height / 2 : 12,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _content(context, round),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, bool round) {
    final style = GoogleFonts.poppins(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: Colors.white,
    );
    switch (_phase) {
      case ConfirmChangePhase.shrinking:
        return const SizedBox.shrink();
      case ConfirmChangePhase.waiting:
        return const SizedBox(
          key: ValueKey('confirm-change-spinner'),
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: Colors.white,
          ),
        );
      case ConfirmChangePhase.success:
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            key: const ValueKey('confirm-change-success'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(context.l10n.paymentMethodChanged, style: style),
            ],
          ),
        );
      case ConfirmChangePhase.idle:
        return Text(
          context.l10n.confirmChange,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
    }
  }
}

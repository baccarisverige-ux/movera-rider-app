import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

/// L-a R1/R3 (owner Q5 A, 2026-11-06): a live build before the server has
/// said where Movera runs. "Checking your area…" with no sample zones and no
/// price; when the read fails, a clear message with Retry instead of an
/// endless wait. Rebuilds with [zones].
class CheckingAreaView extends StatelessWidget {
  const CheckingAreaView({super.key, required this.zones});

  final RiderZonesController zones;

  static const Color _ink = RiderLook.ink;
  static const Color _muted = RiderLook.muted;
  static const Color _accent = RiderLook.ink;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: zones,
      builder: (context, _) {
        final failed = zones.failed;
        return Scaffold(
          key: const ValueKey('checking-area'),
          backgroundColor: Colors.white,
          body: RiderBlueTop(
            coverStatusBar: false,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: l10n.back,
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back, color: _ink),
                      ),
                    ),
                    Expanded(
                      child: PullEndRoom.middle(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: failed
                                  ? RiderPlainDrawing.warning.picture(64)
                                  : const SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: CircularProgressIndicator(
                                        color: _accent,
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              failed
                                  ? l10n.checkingYourAreaFailed
                                  : l10n.checkingYourArea,
                              key: ValueKey(
                                failed
                                    ? 'checking-area-failed'
                                    : 'checking-area-text',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: failed ? 17 : 20,
                                fontWeight: failed
                                    ? FontWeight.w500
                                    : FontWeight.w600,
                                color: failed ? _muted : _ink,
                              ),
                            ),
                            if (failed) ...[
                              const SizedBox(height: 20),
                              Center(
                                child: FilledButton(
                                  key: const ValueKey('checking-area-retry'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _accent,
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: zones.retry,
                                  child: Text(l10n.checkingYourAreaRetry),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

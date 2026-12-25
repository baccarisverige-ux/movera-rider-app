import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/safety_notice.dart';

/// How long the notice stays up. Long enough to read two short lines.
const Duration driverCancelledNoticeDuration = Duration(seconds: 6);

/// Tells the rider their driver dropped the ride while the search for a new
/// one is already running.
///
/// The rider is not asked anything: the ride is still on, so dispatch looks
/// again straight away. This used to be a sheet with a "Keep searching"
/// button, and nothing happened until the rider tapped it.
///
/// Shown on the app-wide messenger, so it stays up while the app moves back
/// to the search screen (or to the reservation) underneath it.
void showDriverCancelledNotice(BuildContext context, {String? driverName}) =>
    _show(context, DriverCancelledNotice(driverName: driverName));

/// L-CANCELLED-BY-WHO: the ride is searching again and nobody named who made
/// the change, so the driver is not blamed: the push's own neutral words.
void showNewDriverSearchNotice(BuildContext context) =>
    _show(context, const NewDriverSearchNotice());

/// Row L-BACK-TO-SEARCH-WORDS: the ride already has its next driver, so
/// never "finding another one". [told]: the driver's cancel was said (its
/// own title); else nobody named who made the change: "Your driver
/// changed".
void showDriverChangedNotice(
  BuildContext context, {
  required String? previous,
  required String? current,
  bool told = false,
}) => _show(
  context,
  DriverChangedNotice(previous: previous, current: current, told: told),
);

void _show(BuildContext context, Widget content) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  SafetyNotice.show(
    messenger,
    SnackBar(
      content: content,
      behavior: SnackBarBehavior.floating,
      duration: driverCancelledNoticeDuration,
      backgroundColor: RiderLook.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

class DriverCancelledNotice extends StatelessWidget {
  const DriverCancelledNotice({super.key, this.driverName});

  final String? driverName;

  String get title => driverName == null
      ? L10n.current.driverCancelled
      : L10n.current.nameCancelled(driverName!);

  static String get body => L10n.current.driverCancelledBody;

  @override
  Widget build(BuildContext context) => _NoticeLines(title: title, body: body);
}

class NewDriverSearchNotice extends StatelessWidget {
  const NewDriverSearchNotice({super.key});

  @override
  Widget build(BuildContext context) => _NoticeLines(
    title: L10n.current.newDriverSearchTitle,
    body: L10n.current.newDriverSearchBody,
  );
}

class DriverChangedNotice extends StatelessWidget {
  const DriverChangedNotice({
    super.key,
    this.previous,
    this.current,
    this.told = false,
  });

  final String? previous;
  final String? current;
  final bool told;

  static bool _named(String? name) => name != null && name.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => _NoticeLines(
    title: told
        ? DriverCancelledNotice(
            driverName: _named(previous) ? previous : null,
          ).title
        : L10n.current.driverChangedTitle,
    body: _named(previous) && _named(current)
        ? L10n.current.driverChangedBody(previous!.trim(), current!.trim())
        : null,
  );
}

class _NoticeLines extends StatelessWidget {
  const _NoticeLines({required this.title, required this.body});

  final String title;

  /// Null: the title alone.
  final String? body;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.autorenew_rounded, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: moveraFont(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (body case final body?) ...[
                const SizedBox(height: 2),
                Text(
                  body,
                  style: moveraFont(
                    fontSize: 13,
                    height: 1.35,
                    color: const Color(0xFFD5DADE),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

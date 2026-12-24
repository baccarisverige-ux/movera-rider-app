import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// Rides > Upcoming with nothing booked: the calendar and the blue car, the
/// words, "Learn how it works" and "Schedule a ride" at the bottom.
class RidesUpcomingEmpty extends StatelessWidget {
  const RidesUpcomingEmpty({
    super.key,
    required this.onHow,
    required this.onSchedule,
  });

  final VoidCallback onHow;
  final VoidCallback onSchedule;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    child: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 20),
              child: Column(
                children: [
                  const SizedBox(
                    key: ValueKey('rides-upcoming-empty-picture'),
                    width: double.infinity,
                    height: 140,
                    child: _CalendarAndCar(),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    context.l10n.noUpcomingRides,
                    style: moveraFont(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: RiderLook.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.l10n.noUpcomingBody,
                    textAlign: TextAlign.center,
                    style: moveraFont(
                      fontSize: 14.5,
                      color: RiderPlain.words,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  MoveraHitArea(
                    label: context.l10n.learnHow,
                    onTap: onHow,
                    child: ExcludeSemantics(
                      child: Text(
                        context.l10n.learnHow,
                        style: moveraFont(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: RiderLook.blueText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ButtonMinHeight(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            onPressed: onSchedule,
            style: riderRoundButtonStyle(height: 56, fontSize: 16.5),
            child: Text(context.l10n.scheduleARide),
          ),
        ),
      ],
    ),
  );
}

class _CalendarAndCar extends StatelessWidget {
  const _CalendarAndCar();

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 172,
      height: 104,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: RiderPlainDrawing.calendar.picture(86),
          ),
          Positioned(
            left: 80,
            top: 9,
            child: RiderPlainDrawing.car.picture(92),
          ),
        ],
      ),
    ),
  );
}

/// The empty Completed / Cancelled list. Words, places and what a screen
/// reader hears are those of the app's other empty lists.
class RidesPastEmpty extends StatelessWidget {
  const RidesPastEmpty({
    super.key,
    required this.completed,
    required this.onBook,
  });

  final bool completed;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = completed ? l10n.noCompletedRides : l10n.noCancelledRides;
    final message = completed ? l10n.noCompletedBody : l10n.noCancelledBody;
    // A title that already ends a sentence gets no extra full stop.
    final ended = RegExp(r'[.!?…。！？؟]$').hasMatch(title.trimRight());
    return Semantics(
      container: true,
      label: '${title.trimRight()}${ended ? '' : '.'} $message',
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KeyedSubtree(
                key: ValueKey(
                  completed ? 'rides-empty-completed' : 'rides-empty-cancelled',
                ),
                child:
                    (completed
                            ? RiderPlainDrawing.car
                            : RiderPlainDrawing.calendar)
                        .picture(64),
              ),
              const SizedBox(height: 18),
              ExcludeSemantics(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: moveraFont(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: RiderLook.ink,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: moveraFont(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: RiderPlain.words,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onBook,
                style: FilledButton.styleFrom(
                  backgroundColor: RiderLook.ink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 13,
                  ),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  l10n.bookARide,
                  style: moveraFont(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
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

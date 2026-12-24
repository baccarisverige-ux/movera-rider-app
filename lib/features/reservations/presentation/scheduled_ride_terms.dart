import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/domain/reservation_policy.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

class ScheduledRideTermsPage extends StatelessWidget {
  const ScheduledRideTermsPage({
    super.key,
    this.controller,
    this.policy,
    this.reservationId,
  });

  final ReservationController? controller;
  final ReservationPolicy? policy;

  /// rider-u169: the reservation the page was opened from. Its own cancel
  /// rule (the zone's rule for its ride type) is the one stated.
  final String? reservationId;

  static Future<void> open(
    BuildContext context, {
    ReservationController? controller,
    String? reservationId,
  }) {
    return Navigator.push(
      context,
      RightToLeftTransition(
        ScheduledRideTermsPage(
          controller: controller,
          reservationId: reservationId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final terms =
        policy ?? controller?.policy ?? AppScope.instance.reservations.policy;
    final reservations = controller ?? AppScope.instance.reservations;
    final id = reservationId;
    final ride = id == null ? null : reservations.byId(id);
    final cancelRule = ride == null
        ? ReservationFormat.cancelRule(reservations.rules)
        : ReservationFormat.cancelRuleOf(reservations.cancelTermsFor(ride));
    Widget text(String words, {Key? key}) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Text(words, key: key, style: RiderTextPart.bodyStyle),
    );
    return RiderInsidePage(
      title: context.l10n.resTermsTitle,
      close: true,
      children: [
        text(
          context.l10n.resTermsOtherFees(cancelRule),
          key: const Key('scheduled-terms-cancel-rule'),
        ),
        text(terms.pricingDisclaimer),
        text(terms.assignmentDisclaimer),
        for (final (i, section) in terms.sections.indexed)
          RiderTextPart(
            title: section.title,
            body: section.body,
            line: i != terms.sections.length - 1,
          ),
      ],
    );
  }
}

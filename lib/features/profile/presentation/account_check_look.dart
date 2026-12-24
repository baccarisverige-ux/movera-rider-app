import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Account check and Security in the rider look (approved picture
/// ov-last.png): the blue top, the grey card and its rows.
class AccountCheckFrame extends StatelessWidget {
  const AccountCheckFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RiderBlueTop(
    sky: RiderTripLook.sky,
    coverStatusBar: false,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
              child: IconButton(
                // maybePop: a page can hold Back while it is busy.
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: RiderLook.ink,
                ),
                tooltip: context.l10n.back,
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class AccountCheckHeadline extends StatelessWidget {
  const AccountCheckHeadline(this.title, {super.key, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: RiderTripLook.text(
            32,
            weight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          style: RiderTripLook.text(
            15,
            color: RiderTripLook.muted,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

/// The small words above a card.
class AccountCheckLabel extends StatelessWidget {
  const AccountCheckLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 20, 10),
    child: Text(
      text,
      style: RiderTripLook.text(
        13,
        weight: FontWeight.w600,
        color: RiderTripLook.muted,
      ),
    ),
  );
}

class AccountCheckCard extends StatelessWidget {
  const AccountCheckCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      color: RiderLook.card,
      borderRadius: BorderRadius.circular(22),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

class AccountCheckTile extends StatelessWidget {
  const AccountCheckTile({
    super.key,
    required this.drawing,
    required this.title,
    required this.body,
    this.trailing,
    this.onTap,
    this.showDivider = true,
  });

  final String drawing;
  final String title;
  final String body;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PointerInterceptor(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(
              children: [
                RiderDrawingSpot(drawing, box: const Size.square(26), size: 33),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: RiderTripLook.text(16, weight: FontWeight.w500),
                      ),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          body,
                          style: RiderTripLook.text(
                            13,
                            color: RiderTripLook.muted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ?trailing,
                if (trailing == null && onTap != null)
                  const SizedBox.square(
                    dimension: 24,
                    child: Center(child: RiderChevron()),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (showDivider)
        const Divider(height: 1, indent: 60, color: RiderLook.cardLine),
    ],
  );
}

/// The round at the end of an Account check row: blue with a check when the
/// step is done, else empty.
class AccountCheckRound extends StatelessWidget {
  const AccountCheckRound({super.key, required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) => Icon(
    done ? Icons.check_circle_rounded : Icons.circle_outlined,
    color: done ? RiderLook.blueText : const Color(0xFF8A94A4),
  );
}

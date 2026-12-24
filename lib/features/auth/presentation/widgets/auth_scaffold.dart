import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/features/auth/presentation/auth_navigation.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_language_button.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_scene.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';
import 'package:movera_rider/features/auth/presentation/widgets/movera_wordmark.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Shared layout of every sign-in step: progress, wordmark, a headline whose
/// last words are blue, the illustration, and a white card holding the form.
///
/// The whole page scrolls when space runs short (small phones, landscape, or
/// the keyboard up), so the card's controls stay reachable.
class AuthScaffold extends StatelessWidget {
  /// The white card's padding on its left and right edge (the card is as
  /// wide as the screen). The code screen sizes six code boxes with it.
  static const cardSidePadding = 20.0;

  const AuthScaffold({
    super.key,
    required this.step,
    this.totalSteps = 3,
    this.onBack,
    required this.headline,
    required this.headlineAccent,
    this.headlineSize = 40,
    this.lede,
    this.hero,
    this.sceneProgress,
    this.sceneKey,
    this.overlay,
    required this.card,
  });

  final int step;
  final int totalSteps;

  /// Null hides the back button (the first screen of the flow).
  final VoidCallback? onBack;

  /// Headline text in ink, followed by [headlineAccent] in blue.
  final String headline;
  final String headlineAccent;
  final double headlineSize;
  final Widget? lede;
  final Widget? hero;
  final Animation<double>? sceneProgress;

  /// Put on the scene, so an [overlay] can find it (the balloon flight).
  final Key? sceneKey;

  /// Painted over the whole page, above the card; never takes touches.
  final Widget? overlay;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Dark clock and icons on the blue, which runs up to the screen's edge.
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AuthColors.ground,
        body: SafeArea(
          bottom: false,
          child: CustomScrollView(
            // Owner 2026-11-22 (iPhone): no bounce. On iOS the default physics
            // pull the page past its edges, baring the ground under the white
            // card. Clamping still scrolls when the form is taller than the
            // screen (keyboard up, small phones), and stops at the edges.
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Stack(
                  children: [
                    _page(context, bottomInset),
                    if (overlay != null)
                      Positioned.fill(child: IgnorePointer(child: overlay)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, double bottomInset) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AuthColors.ground, AuthColors.groundEnd],
              ),
            ),
            child: _top(context),
          ),
        ),
        _card(context, bottomInset),
      ],
    );
  }

  Widget _top(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: _TopBar(step: step, totalSteps: totalSteps, onBack: onBack),
        ),
        if (hero != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: hero!,
          )
        else ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 10, 24, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: MoveraWordmark(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: headline,
                  children: [
                    TextSpan(
                      text: headlineAccent,
                      style: const TextStyle(color: AuthColors.blueText),
                    ),
                  ],
                ),
                style: AuthText.headline(headlineSize),
              ),
            ),
          ),
          if (lede != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 40, 0),
              child: DefaultTextStyle(style: AuthText.lede(), child: lede!),
            ),
        ],
        // Takes whatever height the card leaves, never less than
        // 96: on short screens (landscape, keyboard up) the page
        // scrolls instead of squeezing the form.
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: AuthScene(key: sceneKey, storyProgress: sceneProgress),
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, double bottomInset) {
    // Owner round 3: a white, square card edge to edge, raised
    // over the scene by a shadow cast upward.
    return Container(
      key: const ValueKey('auth-card'),
      padding: EdgeInsets.fromLTRB(
        cardSidePadding,
        22,
        cardSidePadding,
        18 + bottomInset,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 36,
            offset: Offset(0, -14),
          ),
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 6,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          card,
          if (AppEnv.current.authPreview) ...[
            const SizedBox(height: 12),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AuthColors.ink),
              onPressed: () => enterMoveraApp(context),
              child: Text(context.l10n.skipDemo),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.step,
    required this.totalSteps,
    required this.onBack,
  });

  final int step;
  final int totalSteps;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          // UI-11: 48 px, so Back is a full-size target (was 40).
          SizedBox(
            width: 48,
            child: onBack == null
                ? null
                : DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x1A283C5A),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      child: IconButton(
                        tooltip: context.l10n.back,
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.chevron_left_rounded,
                          color: AuthColors.ink,
                          size: 26,
                        ),
                        onPressed: onBack,
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: Semantics(
              label: context.l10n.stepOf('$step', '$totalSteps'),
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= totalSteps; i++) ...[
                    if (i > 1) const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: i == step ? 32 : 20,
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: i == step
                            ? AuthColors.ink
                            : i < step
                            ? AuthColors.stepDone
                            : AuthColors.stepIdle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$step / $totalSteps',
              textAlign: TextAlign.right,
              style: moveraFont(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AuthColors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          // Owner decision 7: the language switch on every sign-in step.
          const AuthLanguageButton(),
        ],
      ),
    );
  }
}

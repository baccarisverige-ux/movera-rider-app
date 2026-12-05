part of 'home.dart';

extension _HomeCollapsedSheet on _HomeState {
  Widget _premiumCollapsedSheet(
    double sheetProgress,
    double detailProgress,
    double sheetHeight, {
    required Widget toggleHandle,
    required Widget whereToCard,
    required Widget Function(double reveal) savedPlacesContent,
    required Widget detailContent,
  }) {
    final promotion = _promotion;
    // The tab bar floats on Home's root Stack (Fable step 4, see
    // home_tab_bar.dart); the content still ends above it.
    final inset = MediaQuery.paddingOf(context).bottom;
    // The sheet's content ends just above the pill's visible top (the bar is
    // drawn at 84% from its bottom edge), after a soft fade.
    final contentEnd =
        sheetHeight - HomeSheetScroll.contentEndFromBottom(inset);
    final placesReveal = Curves.easeOutCubic.transform(
      ((sheetProgress - 0.25) / 0.75).clamp(0.0, 1.0),
    );
    final detailReveal = Curves.easeOutCubic.transform(
      ((detailProgress - 0.15) / 0.85).clamp(0.0, 1.0),
    );
    final ticketVisible = 1 - Curves.easeOutCubic.transform(detailProgress);
    // UI-4: the toggle handle's target is 12 px taller than the 32 px it
    // used to be; half comes out of the padding above, half out of the gap.
    final handleLift = math.min(6.0, ResSize.h * 11);
    // Owner round 4: square corners, raised over the map by an upward
    // shadow (HomeSheetEdge), like the sign-in card over its scene.
    return Container(
      key: const ValueKey('home-sheet-surface'),
      decoration: HomeSheetEdge.decoration,
      child: HorizontalSwipe(
        // Step 6: the sheet swipe selects Payment through the tab state,
        // not while Where to? or a route flow is open (as before).
        onSwipeLeft: () {
          if (_destinationSheetOpen || _routeFlowOpen) return;
          _selectTab(HomeTabs.payment);
        },
        child: SafeArea(
          top: false,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Owner 2026-12-03 ("The content inside the sheet must show
              // only above the tab bar"): the sheet's content ends a small
              // gap above the floating pill, with a soft fade; nothing
              // scrolls under, behind or below the bar.
              ClipRect(
                key: const ValueKey('home-sheet-content-clip'),
                clipper: _ContentAboveBar(contentEnd),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) {
                    final end = (contentEnd / rect.height).clamp(0.0, 1.0);
                    final fade =
                        (ResSize.h * HomeSheetScroll.fade / rect.height).clamp(
                          0.0,
                          end,
                        );
                    return LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, end - fade, end, 1],
                      colors: const [
                        Color(0xFFFFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x00FFFFFF),
                        Color(0x00FFFFFF),
                      ],
                    ).createShader(rect);
                  },
                  child: HomeSheetScroll(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        HomeSheetLayout.sideMargin,
                        ResSize.h * 11 - handleLift,
                        HomeSheetLayout.sideMargin,
                        ResSize.h * 7,
                      ),
                      child: Column(
                        children: [
                          toggleHandle,
                          SizedBox(
                            height: math.max(
                              0.0,
                              ResSize.h * 12 + handleLift - 12,
                            ),
                          ),
                          if (promotion != null)
                            IgnorePointer(
                              ignoring: ticketVisible < 0.6,
                              child: Align(
                                alignment: Alignment.topCenter,
                                heightFactor: ticketVisible,
                                child: Opacity(
                                  opacity: ticketVisible,
                                  child: Transform.translate(
                                    offset: Offset(
                                      0,
                                      -10 * (1 - ticketVisible),
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        bottom: ResSize.h * 10,
                                      ),
                                      // Owner round 1: the "simple row" here;
                                      // the ride list keeps the ticket.
                                      child: PromotionTicket(
                                        promotion: promotion,
                                        flat: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          whereToCard,
                          IgnorePointer(
                            ignoring: sheetProgress < 0.92,
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: sheetProgress,
                              child: savedPlacesContent(placesReveal),
                            ),
                          ),
                          IgnorePointer(
                            ignoring: detailProgress < 0.92,
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: detailProgress,
                              child: Opacity(
                                opacity: detailReveal,
                                child: Transform.translate(
                                  offset: Offset(0, 12 * (1 - detailReveal)),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      top: HomeSheetLayout.sectionGap,
                                    ),
                                    child: detailContent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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

/// Clips the Home sheet's content to end above the floating tab bar (owner
/// 2026-12-03: "The content inside the sheet must show only above the tab
/// bar").
class _ContentAboveBar extends CustomClipper<Rect> {
  const _ContentAboveBar(this.end);

  final double end;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, end.clamp(0.0, size.height));

  @override
  bool shouldReclip(_ContentAboveBar oldClipper) => oldClipper.end != end;
}

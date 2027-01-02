import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The move of Wallet & Payments between its two tabs (owner 2026-12-27,
/// APPROVED-wallet-switch): the white pill glides with a soft spring and the
/// pages follow. [at] runs from 0 to 1 in [glide].
abstract final class WalletTabMove {
  static const glide = Duration(milliseconds: 460);

  /// The pages are there a little before the pill.
  static const _pages = 460 / 420;

  /// The pill gets up to this much longer on its way.
  static const _longer = 16.0;

  /// A quick start, a tiny swing over, a calm end.
  static double spring(double at) {
    if (at <= 0) return 0;
    if (at >= 1) return 1;
    return 1 -
        math.exp(-6.2 * at) *
            (math.cos(5.2 * at) + .95 * math.sin(5.2 * at)) *
            (1 - at * at * at);
  }

  /// Where the pill stands in a track of [width]: [place] 0 is the first
  /// half, 1 the second. It never leaves the track.
  static ({double left, double width}) pill(
    double width,
    double place,
    double at,
  ) {
    final half = width / 2;
    final long =
        half + math.sin(math.pi * math.pow(at.clamp(0.0, 1.0), .7)) * _longer;
    return (left: (half * place).clamp(0.0, width - long), width: long);
  }

  /// How a page looks: the chosen one glides in from its own [side] (-1 left,
  /// 1 right), the other one steps aside to its own and fades.
  static ({double opacity, double dx}) page(
    double at, {
    required bool chosen,
    required int side,
  }) {
    double out(double x) => 1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();
    final k = (at * _pages).clamp(0.0, 1.0);
    return chosen
        ? (opacity: out((k - .18) / .82), dx: (1 - out(k)) * 30 * side)
        : (opacity: 1 - out(k / .45), dx: out(k) * 22 * side);
  }
}

/// The track of the two tabs with the white pill in it.
class WalletTabTrack extends StatelessWidget {
  const WalletTabTrack({super.key, required this.place, required this.at});

  /// Where the pill stands: 0 Wallet, 1 Payments; null: no pill of its own
  /// (large text: each tab paints itself).
  final double? place;
  final double at;

  static const ground = Color(0xFFF4F5F7);
  static const _pillEdge = Border.fromBorderSide(
    BorderSide(color: Color(0xFFE7E7E8)),
  );
  static const _pillShadow = [
    BoxShadow(color: Color(0x1414161E), blurRadius: 3, offset: Offset(0, 1)),
  ];
  static const _round = BorderRadius.all(Radius.circular(21));

  @override
  Widget build(BuildContext context) {
    final place = this.place;
    return DecoratedBox(
      key: const ValueKey('wallet-tab-track'),
      decoration: const BoxDecoration(color: ground, borderRadius: _round),
      child: place == null
          ? null
          : LayoutBuilder(
              builder: (context, box) {
                final pill = WalletTabMove.pill(box.maxWidth, place, at);
                return Stack(
                  children: [
                    Positioned(
                      left: pill.left,
                      width: pill.width,
                      top: 0,
                      bottom: 0,
                      child: const DecoratedBox(
                        key: ValueKey('wallet-tab-pill'),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: _round,
                          border: _pillEdge,
                          boxShadow: _pillShadow,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// The two pages one over the other. Both stay in the tree, so each keeps
/// its place in its list; at rest only the chosen one is painted.
class WalletTabPages extends StatelessWidget {
  const WalletTabPages({
    super.key,
    required this.tab,
    required this.at,
    required this.children,
  });

  final int tab;

  /// 1 at rest.
  final Animation<double> at;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final (index, child) in children.indexed)
          AnimatedBuilder(
            animation: at,
            child: child,
            builder: (context, child) {
              final chosen = index == tab;
              final look = WalletTabMove.page(
                at.value,
                chosen: chosen,
                side: index == 0 ? -1 : 1,
              );
              return Offstage(
                offstage: !chosen && at.value >= 1,
                child: IgnorePointer(
                  ignoring: !chosen,
                  child: ExcludeSemantics(
                    excluding: !chosen,
                    child: ExcludeFocus(
                      excluding: !chosen,
                      child: Opacity(
                        opacity: look.opacity,
                        child: Transform.translate(
                          offset: Offset(look.dx, 0),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}

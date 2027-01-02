// V38 target: the handle, reduce motion, "Try again", and spoken labels.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';

import 'v38_kit.dart';
import '../real_fonts.dart';

/// Every price refused busy (503 server_busy), as test/load/r1 does.
class _BusyServer implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async => throw ApiError(
    code: 'unavailable',
    reason: 'server_busy',
    message: 'The server is busy. Try again in a moment.',
    statusCode: 503,
    retryAfter: const Duration(seconds: 2),
  );
}

void main() {
  // TestFlight 92: the real fonts, so a name's width is the phone's.
  setUpAll(loadRealFonts);
  v38SetUp();
  final handle = find.byKey(kHandle);

  double stopPx(WidgetTester t, String stop) {
    final s = v38Sheet(t);
    final h = t.view.physicalSize.height;
    return switch (stop) {
          'low' => s.minChildSize,
          'middle' => s.snapSizes!.first,
          _ => s.maxChildSize,
        } *
        h;
  }

  for (final (name, size, top, bottom) in v38Phones) {
    // New rider design (owner 2027-01-02): 24 pt now.
    // Owner 2026-12-10 (high top, handle only): the first card starts 23 pt
    // under the sheet top at MIDDLE, and the sort chips at FULL, so the
    // handle's touch area is a full-width 23 pt strip (it was 44 pt tall,
    // which covered the first card and the chips). Trade-off accepted for
    // the owner's design; the strip spans the whole sheet width.
    testWidgets('$name: the handle has a full-width 24 pt touch strip', (
      t,
    ) async {
      await pumpV38(t, size: size, top: top, bottom: bottom);
      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(t, stop);
        expect(
          t.getSize(handle).height,
          closeTo(24, 0.5),
          reason: '24 pt tall at $stop',
        );
        expect(t.getSize(handle).width, greaterThanOrEqualTo(size.width - 1));
      }
      await v38Close(t);
    });

    testWidgets('$name: tap on the handle at all 3 stops', (t) async {
      await pumpV38(t, size: size, top: top, bottom: bottom);
      // LOW: up to MIDDLE or FULL (either is a working tap); MIDDLE: FULL;
      // FULL: back to MIDDLE.
      for (final (from, to) in const [
        ('low', ['middle', 'full']),
        ('middle', ['full']),
        ('full', ['middle']),
      ]) {
        await v38JumpTo(t, from);
        await t.tap(handle);
        await v38Frames(t, 10);
        final px = v38SheetPixels(t);
        expect(
          to.any((s) => (px - stopPx(t, s)).abs() < 1),
          isTrue,
          reason: 'tap at $from lands on one of $to (at $px)',
        );
      }
      await v38Close(t);
    });

    testWidgets('$name: drag on the handle at all 3 stops', (t) async {
      await pumpV38(t, size: size, top: top, bottom: bottom);
      for (final (from, dy, to) in const [
        ('low', -400.0, 'full'),
        ('middle', -400.0, 'full'),
        ('full', 120.0, 'middle'),
      ]) {
        await v38JumpTo(t, from);
        await t.fling(handle, Offset(0, dy), 1500);
        await v38Frames(t, 10);
        expect(
          v38SheetPixels(t),
          closeTo(stopPx(t, to), 1),
          reason: 'drag at $from lands on $to',
        );
      }
      await v38Close(t);
    });
  }

  testWidgets('a tap on the first card just below the handle strip chooses '
      'the ride', (t) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t);
    await v38JumpTo(t, 'middle');
    final layer = t.getRect(handle);
    final ids = v38CardIds(t);
    final first = ids.first;
    // Choose another ride first, so the tap has to change the choice.
    await t.tap(v38Tile(ids[1]).first);
    await v38Frames(t, 3);
    final card = t.getRect(v38Card(first).first);
    // Owner 2026-12-10 (high top): no title; the 23 pt handle strip ends
    // where the first card starts, so it never covers the card.
    expect(
      card.top,
      greaterThanOrEqualTo(layer.bottom - 0.5),
      reason: 'the layer stays above the card',
    );
    final px = v38SheetPixels(t);
    // The card's first 2 pt under its top: the nearest point to the layer.
    await t.tapAt(Offset(card.center.dx, card.top + 2));
    await v38Frames(t, 10);
    expect(
      t
          .getSemantics(v38Tile(first).first)
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull(),
      isTrue,
      reason: 'the first card is chosen',
    );
    // Owner 2026-12-10: the badge shows at FULL only, so choosing a ride
    // no longer changes the LOW card's height or the stops: the sheet keeps
    // its pixels again, on the MIDDLE stop.
    expect(v38SheetPixels(t), closeTo(px, 1), reason: 'sheet not toggled');
    expect(v38SheetPixels(t), closeTo(stopPx(t, 'middle'), 1));
    semantics.dispose();
    await v38Close(t);
  });

  testWidgets('a tap inside the handle strip toggles '
      'the sheet', (t) async {
    await pumpV38(t);
    await v38JumpTo(t, 'middle');
    final layer = t.getRect(handle);
    await t.tapAt(Offset(layer.center.dx, layer.bottom - 3));
    await v38Frames(t, 10);
    expect(v38SheetPixels(t), closeTo(stopPx(t, 'full'), 1));
    await v38Close(t);
  });

  testWidgets('reduce motion: the snap takes 0 ms', (t) async {
    await pumpV38(t, reduceMotion: true);
    await v38JumpTo(t, 'middle');
    await t.tap(handle);
    // One frame: a 0 ms snap is there, a 300 ms one is not.
    await t.pump(const Duration(milliseconds: 16));
    expect(
      v38SheetPixels(t),
      closeTo(stopPx(t, 'full'), 1),
      reason: 'no animation frames with reduce motion',
    );
    await v38Close(t);
  });

  for (final promo in [false, true]) {
    testWidgets('busy: "Try again" is still reachable '
        '(${promo ? 'with' : 'without'} promo)', (t) async {
      await pumpV38(
        t,
        size: const Size(390, 844),
        top: 47,
        promotion: promo,
        quotes: _BusyServer(),
        settle: false,
      );
      await v38Frames(t, 1600); // the 5 automatic retries run out
      final retry = find.byKey(const ValueKey('select-ride-quotes-retry'));
      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(t, stop);
        expect(
          retry.hitTestable(),
          findsOneWidget,
          reason: 'Try again tappable at $stop',
        );
        final r = t.getRect(retry);
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThanOrEqualTo(844));
      }
      await v38Close(t);
    });
  }

  testWidgets('the turning circle has a spoken label: "finding time" when '
      'there is no ETA', (t) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t, quotes: V38Quotes(noEta: true));
    final spin = find.byKey(const ValueKey('select-ride-no-time-comfort'));
    expect(spin, findsOneWidget);
    // Spoken in the ride's own announcement (the tile merges its parts).
    expect(
      t.getSemantics(v38Tile('comfort').first).label.toLowerCase(),
      contains('finding time'),
    );
    semantics.dispose();
    await v38Close(t);
  });

  testWidgets('the turning circle of a busy ride speaks the Busy text '
      '(admin text, else the default "Busy")', (t) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t, quotes: V38Quotes(busy: true));
    final spin = find.byKey(const ValueKey('select-ride-no-time-comfort'));
    expect(spin, findsOneWidget);
    expect(t.getSemantics(v38Tile('comfort').first).label, contains('Busy'));
    semantics.dispose();
    await v38Close(t);
  });

  for (final noEta in [false, true]) {
    testWidgets('one rule: minutes or the turning circle, never both '
        '(${noEta ? 'no ETA' : 'ETA'})', (t) async {
      await pumpV38(t, quotes: V38Quotes(noEta: noEta));
      await v38JumpTo(t, 'full');
      final ids = v38CardIds(t);
      expect(ids, isNotEmpty);
      for (final id in ids) {
        final mins = find.byKey(ValueKey('select-ride-minutes-$id'));
        final spin = find.byKey(ValueKey('select-ride-no-time-$id'));
        expect(
          mins.evaluate().length + spin.evaluate().length,
          1,
          reason: '$id: exactly one of minutes / turning circle',
        );
        expect(spin.evaluate().length, noEta ? 1 : 0, reason: id);
      }
      await v38Close(t);
    });
  }

  testWidgets('seats are spoken like "4 seats"', (t) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t);
    final seats = find.byKey(const ValueKey('select-ride-meta-seats-economy'));
    final n = t.widget<Text>(seats.first).data!;
    expect(
      t.getSemantics(v38Tile('economy').first).label,
      contains('$n seats'),
    );
    semantics.dispose();
    await v38Close(t);
  });

  testWidgets('the chosen ride is announced as selected, at MIDDLE and LOW', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t);
    for (final stop in ['middle', 'low']) {
      await v38JumpTo(t, stop);
      final node = t.getSemantics(
        find
            .byKey(const ValueKey('select-ride-tile-economy'))
            .hitTestable()
            .first,
      );
      expect(
        node.getSemanticsData().flagsCollection.isSelected.toBoolOrNull(),
        isTrue,
        reason: 'selected at $stop',
      );
    }
    semantics.dispose();
    await v38Close(t);
  });
}

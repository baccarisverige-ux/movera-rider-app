import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The tapping machine (owner 2026-12-23, "nobody rests"): from a start
/// page it taps, drags, goes back, changes the text size and the language,
/// by a seeded random. A fault is any exception, a page with nothing
/// visible, or the same page twice on top of each other.
class Pages extends NavigatorObserver {
  final List<Route<dynamic>> stack = [];
  final List<String> log = [];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.add(route);
    log.add('push ${_name(route)}');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.remove(route);
    log.add('pop ${_name(route)}');
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      stack.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      stack[i] = newRoute;
    } else if (newRoute != null) {
      stack.add(newRoute);
    }
  }

  static String _name(Route<dynamic> r) =>
      r.settings.name ?? r.runtimeType.toString();
}

class Machine {
  Machine(this.tester, this.seed) : rnd = Random(seed) {
    final inner = FlutterError.onError;
    // Every error is kept here and judged by [check] (a fault, or a known
    // one), not left to the test binding, which fails a test on its own
    // when two errors come between two checks.
    FlutterError.onError = (details) {
      // Described now: a step later its widget may be gone, and describing
      // it then throws.
      errors.add((details.toString(), details.exceptionAsString(), textScale));
      // TAP_FULL=true: print each error in full (which widget, which page).
      if (const bool.fromEnvironment('TAP_FULL')) {
        debugPrint('FULLERROR $details');
      }
    };
    addTearDown(() => FlutterError.onError = inner);
  }

  /// Faults found, by where they come from (one line each), and the steps
  /// that led to the first of each.
  final Map<String, String> faults = {};

  void _fault(String kind, String key, String detail, {double? at}) {
    final scale = (at ?? textScale) >= 2 ? 'large text' : 'normal text';
    faults.putIfAbsent('$kind $key [$scale]', () => '$detail\n${where()}');
  }

  /// The errors since the last check, each with the text size it came at
  /// (the check reads them a step later).
  final List<(String, String, double)> errors = [];
  final WidgetTester tester;
  final int seed;
  final Random rnd;
  final Pages pages = Pages();
  final List<String> steps = [];
  double textScale = 1;
  String lang = 'en';

  /// The first page is the test's own placeholder (the ride and booked
  /// machines), not a page of the app.
  bool placeholderBase = false;

  /// Frames (100 ms) a page may take before it counts as blank.
  int blankWait = const int.fromEnvironment('TAP_BLANK_WAIT', defaultValue: 25);

  Widget app(Widget home) => ValueListenableBuilder<int>(
    valueListenable: _rebuild,
    builder: (_, _, _) => ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        navigatorKey: moveraNavigatorKey,
        navigatorObservers: [pages],
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  final ValueNotifier<int> _rebuild = ValueNotifier(0);

  String where() =>
      'seed $seed, step ${steps.length} (text $textScale, $lang): ${steps.reversed.take(const int.fromEnvironment('TAP_SHOW', defaultValue: 8)).toList().reversed.join(' > ')} | pages ${pages.log.reversed.take(const int.fromEnvironment('TAP_SHOW', defaultValue: 8)).toList().reversed.join(', ')}';

  Future<void> settle([int frames = 12]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Everything a finger can tap now, on the top page only.
  List<Element> tappables() {
    final out = <Element>[];
    for (final e
        in find
            .byWidgetPredicate(
              (w) =>
                  (w is InkWell && w.onTap != null) ||
                  (w is GestureDetector && w.onTap != null) ||
                  (w is ButtonStyleButton && w.onPressed != null) ||
                  (w is IconButton && w.onPressed != null),
            )
            .hitTestable()
            .evaluate()) {
      out.add(e);
    }
    return out;
  }

  /// Nothing to tap and Back refused (a PopScope that says no, or the
  /// last page), after any spinner has had its time.
  Future<bool> _noWayOut(PageRoute<dynamic> top) async {
    // A test's own placeholder under the pages is no page of the app.
    if (placeholderBase && pages.stack.length <= 1) return false;
    bool stuck() =>
        tappables().isEmpty &&
        find
            .byWidgetPredicate((w) => w is ProgressIndicator)
            .evaluate()
            .isEmpty &&
        (top.popDisposition == RoutePopDisposition.doNotPop ||
            !(moveraNavigatorKey.currentState?.canPop() ?? false));
    if (!stuck()) return false;
    await settle(blankWait);
    return top.isCurrent && stuck();
  }

  /// A ride event in a random order (the ride machine); null: none.
  Future<String> Function(Random rnd)? event;

  Future<void> step() async {
    if (event != null && rnd.nextInt(100) < 18) {
      steps.add(await event!(rnd));
      await settle(rnd.nextInt(10) + 3);
      return;
    }
    final roll = rnd.nextInt(100);
    if (roll < 62) {
      final all = tappables();
      if (all.isEmpty) {
        steps.add('nothing to tap');
        return;
      }
      final e = all[rnd.nextInt(all.length)];
      final label = _label(e);
      steps.add('tap $label');
      final box = e.renderObject;
      if (box is RenderBox && box.hasSize && box.attached) {
        await tester.tapAt(box.localToGlobal(box.size.center(Offset.zero)));
      }
    } else if (roll < 74) {
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final from = Offset(
        size.width * (0.2 + rnd.nextDouble() * 0.6),
        size.height * (0.3 + rnd.nextDouble() * 0.6),
      );
      final by = Offset(
        0,
        (rnd.nextBool() ? -1 : 1) * (80 + rnd.nextInt(400)) * 1.0,
      );
      steps.add('drag ${by.dy.round()}');
      await tester.dragFrom(from, by);
    } else if (roll < 86) {
      steps.add('back');
      await moveraNavigatorKey.currentState?.maybePop();
    } else if (roll < 93) {
      textScale = const [1.0, 1.3, 2.0, 3.12][rnd.nextInt(4)];
      steps.add('text $textScale');
      _rebuild.value++;
    } else {
      lang = const ['en', 'sv', 'fr'][rnd.nextInt(3)];
      steps.add('lang $lang');
      L10n.use(lang);
      _rebuild.value++;
    }
    await settle(rnd.nextInt(10) + 3);
  }

  String _label(Element e) {
    String? text;
    void visit(Element c) {
      if (text != null) return;
      final w = c.widget;
      if (w is Text) text = w.data ?? w.textSpan?.toPlainText();
      if (w is Icon) text = 'icon ${w.icon?.codePoint.toRadixString(16)}';
      if (w is Semantics && w.properties.label != null) {
        text = w.properties.label;
      }
      c.visitChildren(visit);
    }

    visit(e);
    final key = e.widget.key;
    return '${key is ValueKey ? '${key.value} ' : ''}"${(text ?? e.widget.runtimeType.toString()).replaceAll('\n', ' ')}"';
  }

  /// The faults the owner saw today and no test saw.
  Future<void> check() async {
    // The page count after each step, in every fault report.
    if (steps.isNotEmpty && !steps.last.endsWith('p)')) {
      steps[steps.length - 1] = '${steps.last} (${pages.stack.length}p)';
    }
    final thrown = tester.takeException();
    if (thrown != null) {
      errors.add(('$thrown', '$thrown', textScale));
    }
    if (errors.isNotEmpty) {
      for (final (full, message, scale) in errors) {
        final deep = full
            .split('\n')
            .where(
              (l) =>
                  l.contains('lib/') ||
                  l.contains('creator') ||
                  l.contains('overflowed') ||
                  l.contains('was:'),
            )
            .take(12)
            .join('\n');
        final first = message.split('\n').first;
        final at = RegExp(r'lib/[^\s)]+').firstMatch(deep)?.group(0) ?? first;
        _fault('EXCEPTION', at, deep.isEmpty ? first : deep, at: scale);
      }
      errors.clear();
      return;
    }
    final top = pages.stack.isEmpty ? null : pages.stack.last;
    if (top is PageRoute && top.isCurrent) {
      final visible = find
          .byWidgetPredicate(
            (w) => w is Text || w is RichText || w is Icon || w is Image,
          )
          .hitTestable();
      if (visible.evaluate().isEmpty) {
        // A page that is still sliding in is not blank: wait it out once.
        await settle(blankWait);
        // A spinner over the page is a wait, not a blank page. Some waits
        // count real seconds (the first GPS fix, up to 8 s), and a test's
        // clock runs faster: wait 60 s of test time and 12 s of real time
        // before calling it stuck.
        final real = Stopwatch()..start();
        var fake = 0;
        while (find
                .byWidgetPredicate((w) => w is ProgressIndicator)
                .evaluate()
                .isNotEmpty &&
            (fake < 600 || real.elapsed < const Duration(seconds: 12))) {
          await tester.pump(const Duration(milliseconds: 100));
          fake++;
          if (fake > 3000) break;
        }
        if (fake > 0) {
          // The wait ended: a next page may still be sliding in over it.
          await settle(blankWait);
          final now = pages.stack.isEmpty ? null : pages.stack.last;
          if (!identical(now, top)) return;
        }
        if (find
            .byWidgetPredicate(
              (w) => w is Text || w is RichText || w is Icon || w is Image,
            )
            .hitTestable()
            .evaluate()
            .isNotEmpty) {
          return;
        }
        final kinds = <String>{};
        void walk(Element e) {
          final t = e.widget.runtimeType.toString();
          if (!t.startsWith('_')) kinds.add(t);
          if (kinds.length < 400) e.visitChildren(walk);
        }

        final sub = top.subtreeContext;
        if (sub != null) (sub as Element).visitChildren(walk);
        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        final hit = tester.hitTestOnBinding(size.center(Offset.zero));
        final hits = hit.path
            .map((e) => e.target.runtimeType.toString())
            .where((t) => !t.startsWith('_'))
            .take(14)
            .join(' < ');
        final chain = <String>[];
        final creator = hit.path.isEmpty
            ? null
            : (hit.path.first.target as RenderObject).debugCreator;
        if (creator is DebugCreator) {
          creator.element.visitAncestorElements((a) {
            final t = a.widget.runtimeType.toString();
            if (!t.startsWith('_')) {
              final k = a.widget.key;
              chain.add(k is ValueKey ? '$t(${k.value})' : t);
            }
            return chain.length < 40;
          });
        }
        final spin = <String>[];
        final spinners = find
            .byWidgetPredicate((w) => w is ProgressIndicator)
            .evaluate();
        if (spinners.isNotEmpty) {
          spinners.first.visitAncestorElements((a) {
            final t = a.widget.runtimeType.toString();
            if (!t.startsWith('_')) {
              final k = a.widget.key;
              spin.add(k is ValueKey ? '$t(${k.value})' : t);
            }
            return spin.length < 30;
          });
        }
        kinds.add(
          '|| center hits: $hits || chain: ${chain.join(' < ')} || spinner: ${spin.join(' < ')}',
        );
        _fault(
          find
                  .byWidgetPredicate((w) => w is ProgressIndicator)
                  .evaluate()
                  .isNotEmpty
              ? (find
                        .byWidgetPredicate((w) => w is DeferredScreen)
                        .evaluate()
                        .isNotEmpty
                    ? 'STUCK BUSY (deferred load)'
                    : 'STUCK BUSY')
              : 'BLANK',
          Pages._name(top),
          'BLANK PAGE ${Pages._name(top)}; widgets: ${kinds.where((k) => !const {'Padding', 'Align', 'SizedBox', 'Builder', 'Semantics', 'MediaQuery', 'KeyedSubtree', 'RepaintBoundary', 'Container', 'DecoratedBox', 'ConstrainedBox', 'Listener', 'Material', 'AnimatedBuilder'}.contains(k)).take(80).join(', ')} ${kinds.last}',
        );
        await moveraNavigatorKey.currentState?.maybePop();
        return;
      }
    }
    if (top is PageRoute && top.isCurrent && await _noWayOut(top)) {
      _fault(
        'NO WAY OUT',
        Pages._name(top),
        'NO WAY OUT ${Pages._name(top)}: nothing to tap and Back is refused',
      );
    }
    final page = pages.stack.whereType<PageRoute<dynamic>>().toList();
    if (page.length >= 2) {
      final a = page[page.length - 1], b = page[page.length - 2];
      final na = a.settings.name, nb = b.settings.name;
      if (na != null && na == nb) {
        _fault('DOUBLE', na, 'DOUBLE PAGE $na');
      }
    }
  }
}

/// Seeds from the environment: TAP_SEEDS=1-200 or 7,9; default the CI set.
List<int> seeds(List<int> ci) {
  const raw = String.fromEnvironment('TAP_SEEDS');
  if (raw.isEmpty) return ci;
  final out = <int>[];
  for (final part in raw.split(',')) {
    final r = part.split('-');
    if (r.length == 2) {
      for (var i = int.parse(r[0]); i <= int.parse(r[1]); i++) {
        out.add(i);
      }
    } else {
      out.add(int.parse(part));
    }
  }
  return out;
}

// Keep the analyzer quiet about the imports used only by some helpers.
// ignore: unused_element
void _unused() => [kIsWeb, PointerDeviceKind.touch, RenderParagraph];

/// Faults the machine found on 2026-12-23 that are reported and wait for a
/// decision (most are screens the owner is designing). They are printed as
/// KNOWN and do not make the run red; any other fault does. Remove a line
/// once its fault is repaired, so it can never come back unseen.
const knownFaults = <String, String>{
  // Large text (2x and more): a row or button wider than the phone.
  'address_suggestion_list.dart:277': 'T-LARGE-TEXT search screen (owner)',
  'confirm_pickup_spot.dart:350': 'T-LARGE-TEXT pickup screen (owner)',
  'ride_history.dart:312': 'T-LARGE-TEXT ride history',
  'ride_history.dart:530': 'T-LARGE-TEXT ride history',
  'home_route_flow.dart:1242': 'T-LARGE-TEXT Home saved places',
  'home_route_flow.dart:1279': 'T-LARGE-TEXT Home saved places',
  'places_popup.dart:133': 'T-LARGE-TEXT places popup',
  'address_picker_layout.dart:32': 'T-LARGE-TEXT address picker',
  'select_date_time.dart:': 'T-LARGE-TEXT Book later time screen',
  'select_ride_pickers.dart:54': 'T-LARGE-TEXT Choose a ride (owner)',
  'support.dart:': 'T-LARGE-TEXT support pages',
  'support_widgets.dart:44': 'T-LARGE-TEXT support pages',
  'route_picker_page.dart:1312': 'T-LARGE-TEXT Plan your ride',
  'cancel_ride_sheet.dart:299': 'T-LARGE-TEXT cancel sheet',
  'cancel_reason_sheet.dart:266': 'T-LARGE-TEXT cancel reasons',
  'cancel_look.dart:282': 'T-LARGE-TEXT cancel and cancelled pill',
  // Flutter's own follow-ups of an overflow above (no file of their own).
  'RenderFlex overflowed': 'T-LARGE-TEXT (same overflow)',
  'Multiple exceptions': 'T-LARGE-TEXT (same overflow)',
  // Debug only: switch rows in a coloured card hide their tap ripple
  // (trip share page; audit_fix_trip_share_checkbox_test ignores it too).
  'ink splashes may be invisible': 'T-SHARE-ROW-INK',
  // Test only: Dart keeps one load per deferred library for the whole test
  // process; a load begun in a test that ended never finishes in the next
  // (each test has its own clock). On a phone there is one. The same seed
  // alone passes.
  'STUCK BUSY (deferred load)': 'T-ARTIFACT-DEFERRED',
  // A cancel sheet under another page, closed by a driver match, popped
  // that page with its yes/no (cancel_ride_sheet.dart _close). Repaired on
  // claude/rd1-cancel-look (not merged): remove this line once it is.
  'pop a route with a result of type bool': 'T-CANCEL-SHEET-POP',
  'upcoming_reservation.dart:755': 'T-LARGE-TEXT booked ride page',
  // Debug only: a list rebuilt under a finger that is still dragging
  // (Choose a ride, owner).
  "'_hold == null'": 'T-SCROLL-HOLD',
};

/// The faults of [m] that are not in [knownFaults]; the known ones are
/// printed.
List<String> newFaults(Machine m) {
  final out = <String>[];
  for (final key in m.faults.keys) {
    final known = knownFaults.entries
        .where((k) => key.contains(k.key))
        .map((k) => k.value)
        .firstOrNull;
    final large = key.endsWith('[large text]');
    // A known overflow counts only where it was seen: at large text.
    final isLargeOnly = known != null && known.startsWith('T-LARGE-TEXT');
    if (known != null && (!isLargeOnly || large)) {
      // ignore: avoid_print
      print('KNOWN seed ${m.seed} :: $known :: $key');
    } else {
      out.add(key);
    }
  }
  return out;
}

// INVESTIGATION PROBE (not committed to the app). Glass tab bar audit
// 2026-12-04: drives the REAL Home on iOS at 402x874 (inset 34 bottom,
// 62 top) and logs every 16 ms frame: both bars' lens, route stack, page
// slide, and (optionally) PNG frames for videos.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

const _w = 402.0, _h = 874.0;
final _outRoot = Platform.environment['PROBE_OUT'] ?? '/tmp/glass_probe';
final _video = Platform.environment['PROBE_VIDEO'] == '1';

final _shot = GlobalKey();
final _log = <Map<String, Object?>>[];
final _events = <String>[];
var _frameNo = 0;
var _t = 0;
late String _dir;

class _Obs extends NavigatorObserver {
  String _n(Route<dynamic>? r) =>
      r == null ? '-' : '${r.runtimeType}'.split('<').first;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _events.add('t=$_t PUSH ${_n(route)}');
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _events.add('t=$_t POP ${_n(route)}');
  @override
  void didStartUserGesture(Route<dynamic> r, Route<dynamic>? p) =>
      _events.add('t=$_t USER-GESTURE-START ${_n(r)}');
  @override
  void didStopUserGesture() => _events.add('t=$_t USER-GESTURE-STOP');
}

final _obs = _Obs();

Future<void> _fonts() async {
  ByteData b(String p) => ByteData.sublistView(File(p).readAsBytesSync());
  const f =
      '/tmp/claude-0/-home-user/d060db8a-999b-50ab-b1f5-d1356b0c784a/scratchpad/fonts/';
  const map = {
    100: 'Regular',
    200: 'Regular',
    300: 'Regular',
    400: 'Regular',
    500: 'Medium',
    600: 'SemiBold',
    700: 'Bold',
    800: 'Bold',
    900: 'Bold',
  };
  for (final e in map.entries) {
    final name = e.key == 400 ? 'Poppins_regular' : 'Poppins_${e.key}';
    await (FontLoader(
      name,
    )..addFont(Future.value(b('${f}Poppins-${e.value}.ttf')))).load();
  }
  await (FontLoader(
    'Poppins',
  )..addFont(Future.value(b('${f}Poppins-Regular.ttf')))).load();
  for (final w in [400, 500, 600, 700, 800]) {
    final file = w >= 800 ? '800' : (w >= 600 ? '600' : '500');
    final name = w == 400 ? 'Urbanist_regular' : 'Urbanist_$w';
    await (FontLoader(
      name,
    )..addFont(Future.value(b('${f}Urbanist-$file.ttf')))).load();
  }
  const mf =
      '/tmp/claude-0/-home-user/d060db8a-999b-50ab-b1f5-d1356b0c784a/scratchpad/flutter347/bin/cache/artifacts/material_fonts/';
  final r = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold']) {
    r.addFont(Future.value(b('${mf}Roboto-$w.ttf')));
  }
  await r.load();
  for (final fam in [
    '.SF Pro Text',
    '.SF Pro Display',
    '.SF UI Text',
    '.SF UI Display',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
  ]) {
    final l = FontLoader(fam);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      l.addFont(
        Future.value(b('/usr/share/fonts/opentype/inter/Inter-$w.otf')),
      );
    }
    await l.load();
  }
  await (FontLoader(
    'MaterialIcons',
  )..addFont(Future.value(b('${mf}MaterialIcons-Regular.otf')))).load();
}

Map<String, Object?> _bar(WidgetTester t, String key, [int n = 0]) {
  final all = find.byKey(ValueKey(key), skipOffstage: false);
  if (all.evaluate().length <= n) return {'present': false};
  final surf = all.at(n);
  final onstage = find
      .byKey(ValueKey(key))
      .evaluate()
      .contains(surf.evaluate().first);
  final row = find.descendant(
    of: surf.first,
    matching: find.byType(LiquidGlassNavRow, skipOffstage: false),
    skipOffstage: false,
  );
  final st = t.state<LiquidGlassNavRowState>(row.first);
  final lens = find.descendant(
    of: surf.first,
    matching: find.byKey(
      const ValueKey('liquid-glass-lens'),
      skipOffstage: false,
    ),
    skipOffstage: false,
  );
  final sr = t.getRect(surf.first);
  final lr = t.getRect(lens.first);
  // Effective opacity / visibility: is any ancestor route offstage?
  return {
    'present': true,
    'onstage': onstage,
    'barX': double.parse(sr.left.toStringAsFixed(1)),
    'barY': double.parse(sr.top.toStringAsFixed(1)),
    'barW': double.parse(sr.width.toStringAsFixed(1)),
    'lensCx': double.parse(lr.center.dx.toStringAsFixed(1)),
    'lensW': double.parse(lr.width.toStringAsFixed(1)),
    'lensH': double.parse(lr.height.toStringAsFixed(1)),
    'pos': double.parse(st.position.toStringAsFixed(3)),
    'touch': double.parse(st.touch.toStringAsFixed(2)),
    'pending': st.pending,
    'pressed': st.pressed,
  };
}

Future<void> _frame(WidgetTester t, {String note = ''}) async {
  await t.pump(const Duration(milliseconds: 16));
  _t += 16;
  _frameNo++;
  final nav = moveraNavigatorKey.currentState!;
  // ignore: unused_local_variable
  var depth = 0;
  nav.popUntil((r) {
    depth++;
    return true;
  });
  _log.add({
    't': _t,
    'note': note,
    'home': _bar(t, 'home-tab-bar-surface'),
    'routeAnimating': _routesAnimating(),
    'maps': find.byType(CustomGoogleMap, skipOffstage: false).evaluate().length,
    'layer': _layerOpacity(),
  });
  if (_video) {
    final ro =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await ro.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_dir/f${_frameNo.toString().padLeft(4, '0')}.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
      img.dispose();
    });
  }
}

/// Step 5: the tab layer's opacity (0 when it shows nothing).
double _layerOpacity() {
  final fade = find.descendant(
    of: find.byType(HomeTabLayer, skipOffstage: false),
    matching: find.byType(FadeTransition, skipOffstage: false),
    skipOffstage: false,
  );
  final e = fade.evaluate();
  if (e.isEmpty) return 0;
  return double.parse(
    (e.first.widget as FadeTransition).opacity.value.toStringAsFixed(3),
  );
}

String _routesAnimating() {
  final out = <String>[];
  void visit(Element e) {
    final w = e.widget;
    if (w is SlideTransition || w is FadeTransition) {
      // skip
    }
    e.visitChildElements(visit);
  }

  // Cheap: report the ModalRoute animations via the navigator's history.
  final nav = moveraNavigatorKey.currentState;
  if (nav == null) return '';
  nav.context.visitChildElements(visit);
  for (final r in _routes) {
    final a = r.animation;
    if (a == null) continue;
    out.add(
      '${'${r.runtimeType}'.split('<').first}:${a.value.toStringAsFixed(2)}'
      '${r.secondaryAnimation!.value > 0 ? '/sec${r.secondaryAnimation!.value.toStringAsFixed(2)}' : ''}',
    );
  }
  return out.join(' ');
}

final _routes = <ModalRoute<dynamic>>[];

class _Track extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is ModalRoute) _routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // keep while animating out; removed in didRemove-like via check below
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _routes.remove(route);
    });
  }
}

Future<void> _frames(WidgetTester t, int n, {String note = ''}) async {
  for (var i = 0; i < n; i++) {
    await _frame(t, note: i == 0 ? note : '');
  }
}

/// Global centre of tab [i] on the bar with [key].
Offset _tab(WidgetTester t, String key, int i) {
  final r = t.getRect(find.byKey(ValueKey(key)).first);
  // padding 4*w each side; 4 equal slots; bar drawn at 0.84 from bottom
  // centre, getRect already includes the transform.
  final inner = r.width - 2 * 4 * 0.84 * ResSize.w;
  return Offset(
    r.left + 4 * 0.84 * ResSize.w + inner * (i + 0.5) / 4,
    r.center.dy,
  );
}

Future<void> _pumpHome(WidgetTester t, String name) async {
  t.view.physicalSize = const Size(_w * 3, _h * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  t.view.viewPadding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  _dir = '$_outRoot/$name';
  Directory(_dir).createSync(recursive: true);
  _log.clear();
  _events.clear();
  _routes.clear();
  _frameNo = 0;
  _t = 0;
  await t.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: moveraNavigatorKey,
          navigatorObservers: [_obs, _Track()],
          home: const Home(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  _t = 0;
}

Future<void> _end(WidgetTester t, String name) async {
  File('$_dir/probe.json').writeAsStringSync(
    const JsonEncoder.withIndent(
      ' ',
    ).convert({'events': _events, 'frames': _log}),
  );
  // Compact text table.
  final b = StringBuffer('events:\n${_events.join('\n')}\n\n');
  b.writeln(
    't | HOME on? x,y lensCx pos touch pend | PAGE on? x,y lensCx pos touch pend | routes | note',
  );
  for (final f in _log) {
    String s(Object? m) {
      final x = m! as Map;
      if (x['present'] != true) return '-';
      return '${x['onstage'] == true ? 'ON ' : 'off'} ${x['barX']},${x['barY']} '
          'cx=${x['lensCx']} w=${x['lensW']} p=${x['pos']} tc=${x['touch']} pd=${x['pending']}';
    }

    b.writeln(
      '${f['t']} | ${s(f['home'])} | layer ${f['layer']} | ${f['routeAnimating']} | ${f['note']}',
    );
  }
  File('$_dir/probe.txt').writeAsStringSync(b.toString());
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 6));
  debugDefaultTargetPlatformOverride = null;
}

// ---- Expectations (PROBE_EXPECT=1): each encodes "smooth, like iOS". ----
List<int> _ev(String kind) => [
  for (final e in _events)
    if (e.contains(' $kind')) int.parse(e.split(' ').first.substring(2)),
];
int _evAt(String kind, [int n = 0]) => _ev(kind)[n];
Map _hb(Map f) => f['home'] as Map;

/// Frames where the one bar is not where it was on the first frame.
int _barNotSteady() {
  final first = _hb(_log.first);
  return _log.where((f) {
    final b = _hb(f);
    return ((b['barX'] as num) - (first['barX'] as num)).abs() > 0.1 ||
        ((b['barY'] as num) - (first['barY'] as num)).abs() > 0.1;
  }).length;
}

double _lay(Map f) => (f['layer'] as num).toDouble();

/// Frames after [t] where the tab layer is not fully in (Home shows).
int _layerGapsAfter(int t) =>
    _log.where((f) => (f['t'] as int) > t && _lay(f) < 1).length;

int _firstLayerShown({int after = 0}) =>
    _log.firstWhere(
          (f) => (f['t'] as int) >= after && _lay(f) > 0,
          orElse: () => {'t': 99999},
        )['t']
        as int;

/// Total distance the (one) bar's lens travels after [t].
double _lensPathAfter(int t) {
  final ps = [
    for (final f in _log)
      if ((f['t'] as int) >= t) (_hb(f)['pos'] as num).toDouble(),
  ];
  var d = 0.0;
  for (var i = 1; i < ps.length; i++) {
    d += (ps[i] - ps[i - 1]).abs();
  }
  return d;
}

double _lastPos() => (_hb(_log.last)['pos'] as num).toDouble();

// Step 5 (one still bar, tab layer): Payment and Account are a layer over
// Home under the one bar; no route is pushed for a tab.
final Map<String, void Function()> _expect = {
  'A_home_tap_payment': () {
    final up = _evAt('TAP-UP');
    expect(
      _firstLayerShown(after: up) - up,
      lessThanOrEqualTo(100),
      reason: 'the tab page shows within 100 ms of touch-up',
    );
    expect(_barNotSteady(), 0, reason: 'one still bar');
    expect(_ev('PUSH').length, 1, reason: 'no route for a tab');
  },
  'B_home_tap_account': () {
    expect(_barNotSteady(), 0);
    expect(_ev('PUSH').length, 1);
  },
  'C_home_tap_schedule': () {
    expect(_ev('PUSH').length, 2);
  },
  'D_home_tap_home': () => expect(_ev('PUSH').length, 1),
  'E_payment_tap_account': () {
    final up = _evAt('TAP-UP', 1);
    expect(_layerGapsAfter(up), 0, reason: 'Home never shows between tabs');
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 3);
  },
  'F_payment_tap_home': () {
    final up = _evAt('TAP-UP', 1);
    expect(_lastPos(), 0);
    expect(
      _lensPathAfter(up),
      lessThan(1.16),
      reason: 'the lens moves Payment->Home once',
    );
  },
  'G_account_tap_payment': () {
    final up = _evAt('TAP-UP', 1);
    expect(_layerGapsAfter(up), 0, reason: 'Home shows between tabs');
    expect(_lastPos(), 1);
  },
  // Step 8: the lens glides Payment -> Schedule once, Schedule's page
  // opens (one push), and once it covers Home the tab is Home (the lens is
  // set there out of sight).
  'H_payment_tap_schedule': () {
    final up = _evAt('TAP-UP', 1);
    final push = _evAt('PUSH', 1);
    final ps = [
      for (final f in _log)
        if ((f['t'] as int) >= up && (f['t'] as int) < push)
          (_hb(f)['pos'] as num).toDouble(),
    ];
    var d = 0.0;
    for (var i = 1; i < ps.length; i++) {
      d += (ps[i] - ps[i - 1]).abs();
    }
    expect(d, lessThan(1.16), reason: 'one move towards Schedule: $ps');
    expect(_ev('PUSH').length, 2);
    expect(_lastPos(), 0, reason: 'Home selected under Schedule');
  },
  'I_home_slide_to_payment': () {
    final up = _evAt('SLIDE-UP');
    expect(_firstLayerShown(after: up) - up, lessThanOrEqualTo(50));
  },
  'J_home_flick_to_account': () => expect(_barNotSteady(), 0),
  'K_home_slide_back_same': () {
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 0);
  },
  'L_home_slide_off_bar': () => expect(_ev('PUSH').length, 1),
  'L2_home_slide_then_off_bar': () {
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 0, reason: 'finger left the bar: nothing opens');
  },
  // Strict since step 5: tap Payment, tap Account 160 ms later -> Account
  // selected, zero pushes, the lens ends on Account without going back
  // through Home.
  'M_tap_during_animation': () {
    final second = _evAt('TAP-UP', 1);
    final at = _log.lastWhere((f) => (f['t'] as int) <= second);
    final from = (_hb(at)['pos'] as num).toDouble();
    final after = [
      for (final f in _log)
        if ((f['t'] as int) > second) (_hb(f)['pos'] as num).toDouble(),
    ];
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 3);
    expect(
      after.reduce((a, b) => a < b ? a : b),
      greaterThanOrEqualTo(from - 0.01),
    );
  },
  'N_double_tap_payment': () {
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 1);
  },
  'O_tap_while_sheet_moves': () {
    expect(_ev('PUSH').length, 1);
    expect(_lastPos(), 1);
  },
  // P and P2 (step 5): an edge drag on Payment starts no route animation.
  'P_payment_system_back_swipe': () =>
      expect(_ev('USER-GESTURE-START'), isEmpty),
  'P2_payment_edge_swipe_cancelled': () =>
      expect(_ev('USER-GESTURE-START'), isEmpty),
  'Q_payment_nav_pop': () {
    final back = _evAt('maybePop');
    expect(_lastPos(), 0);
    expect(_lensPathAfter(back), lessThan(1.16), reason: 'moves once');
  },
  // Step 6: the sheet swipe selects Payment like the bar: the lens moves
  // 0 -> 1 once, the layer fades in, no route.
  'R_sheet_swipe_left': () {
    final up = _evAt('SWIPE-UP');
    expect(_lastPos(), 1);
    expect(_lensPathAfter(up - 16), lessThan(1.16), reason: 'moves once');
    expect(_firstLayerShown(after: up - 16) - up, lessThanOrEqualTo(100));
    expect(_ev('PUSH').length, 1);
  },
  'S_payment_slide_to_account': () {
    final up = _evAt('SLIDE-UP');
    expect(_layerGapsAfter(up), 0, reason: 'Home shows between tabs');
    expect(_lastPos(), 3);
  },
};

void main() {
  // Local probe only (needs local fonts, writes frame PNGs): runs when
  // PROBE_RUN=1 or PROBE_EXPECT=1; normal CI sees an empty file.
  final env = Platform.environment;
  if (env['PROBE_RUN'] != '1' && env['PROBE_EXPECT'] != '1') return;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  // Step 5: one bar (Home's) on Home and on the tab pages.
  const home = 'home-tab-bar-surface', page = home;

  Future<void> tap(WidgetTester t, String bar, int i) async {
    final g = await t.startGesture(_tab(t, bar, i));
    await _frame(t, note: 'DOWN $bar#$i');
    await _frame(t);
    await g.up();
    _events.add('t=$_t TAP-UP $bar#$i');
  }

  Future<void> slide(
    WidgetTester t,
    String bar,
    int from,
    int to, {
    int steps = 20,
    double liftDy = 0,
  }) async {
    final a = _tab(t, bar, from), b = _tab(t, bar, to);
    final g = await t.startGesture(a);
    await _frame(t, note: 'DOWN $bar#$from');
    for (var i = 1; i <= steps; i++) {
      await g.moveTo(
        Offset.lerp(a, b, i / steps)! + Offset(0, liftDy * i / steps),
      );
      await _frame(t);
    }
    await g.up();
    _events.add('t=$_t SLIDE-UP $bar#$from->#$to');
  }

  final cases = <String, Future<void> Function(WidgetTester)>{
    'A_home_tap_payment': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70);
    },
    'B_home_tap_account': (t) async {
      await tap(t, home, 3);
      await _frames(t, 70);
    },
    'C_home_tap_schedule': (t) async {
      await tap(t, home, 2);
      await _frames(t, 80);
    },
    'D_home_tap_home': (t) async {
      await tap(t, home, 0);
      await _frames(t, 30);
    },
    'E_payment_tap_account': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      await tap(t, page, 3);
      await _frames(t, 80);
    },
    'F_payment_tap_home': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      await tap(t, page, 0);
      await _frames(t, 80);
    },
    'G_account_tap_payment': (t) async {
      await tap(t, home, 3);
      await _frames(t, 70, note: 'settle on Account');
      await tap(t, page, 1);
      await _frames(t, 80);
    },
    'H_payment_tap_schedule': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      await tap(t, page, 2);
      await _frames(t, 90);
    },
    'I_home_slide_to_payment': (t) async {
      await slide(t, home, 0, 1, steps: 25);
      await _frames(t, 70);
    },
    'J_home_flick_to_account': (t) async {
      await slide(t, home, 0, 3, steps: 5);
      await _frames(t, 70);
    },
    'K_home_slide_back_same': (t) async {
      final a = _tab(t, home, 0), b = _tab(t, home, 2);
      final g = await t.startGesture(a);
      await _frame(t, note: 'DOWN');
      for (var i = 1; i <= 15; i++) {
        await g.moveTo(Offset.lerp(a, b, i / 15)!);
        await _frame(t);
      }
      for (var i = 1; i <= 15; i++) {
        await g.moveTo(Offset.lerp(b, a, i / 15)!);
        await _frame(t);
      }
      await g.up();
      _events.add('t=$_t UP back on Home');
      await _frames(t, 40);
    },
    'L_home_slide_off_bar': (t) async {
      await slide(t, home, 0, 1, steps: 20, liftDy: -250);
      await _frames(t, 70);
    },
    'M_tap_during_animation': (t) async {
      await tap(t, home, 1);
      await _frames(t, 8);
      await tap(t, home, 3);
      await _frames(t, 80);
    },
    'N_double_tap_payment': (t) async {
      await tap(t, home, 1);
      await _frames(t, 3);
      await tap(t, home, 1);
      await _frames(t, 80);
      _events.add('routes now: ${_routes.length}');
    },
    'O_tap_while_sheet_moves': (t) async {
      // Toggle the sheet up by dragging the sheet surface, then tap mid-move.
      final s = find.byKey(const ValueKey('home-sheet-surface'));
      final c = t.getRect(s).topCenter + const Offset(0, 20);
      final g = await t.startGesture(c);
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(const Offset(0, -40));
        await _frame(t, note: i == 1 ? 'sheet drag' : '');
      }
      await g.up();
      await _frames(t, 4, note: 'sheet released, moving');
      await tap(t, home, 1);
      await _frames(t, 80);
    },
    'P_payment_system_back_swipe': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      // iOS edge swipe back.
      final g = await t.startGesture(const Offset(2, 400));
      for (var i = 1; i <= 15; i++) {
        await g.moveBy(const Offset(20, 0));
        await _frame(t, note: i == 1 ? 'edge swipe' : '');
      }
      await g.up();
      _events.add('t=$_t EDGE-UP');
      await _frames(t, 60);
    },
    'L2_home_slide_then_off_bar': (t) async {
      final a = _tab(t, home, 0), b = _tab(t, home, 1);
      final g = await t.startGesture(a);
      await _frame(t, note: 'DOWN');
      for (var i = 1; i <= 12; i++) {
        await g.moveTo(Offset.lerp(a, b, i / 12)!);
        await _frame(t);
      }
      for (var i = 1; i <= 12; i++) {
        await g.moveBy(const Offset(0, -25));
        await _frame(t, note: i == 1 ? 'finger leaves bar upward' : '');
      }
      await g.up();
      _events.add('t=$_t UP 300pt above the bar');
      await _frames(t, 70);
    },
    'P2_payment_edge_swipe_cancelled': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      final g = await t.startGesture(const Offset(2, 400));
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(const Offset(15, 0));
        await _frame(t, note: i == 1 ? 'edge swipe 90pt' : '');
      }
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(const Offset(-15, 0));
        await _frame(t);
      }
      await g.up();
      _events.add('t=$_t EDGE-UP (cancelled, back at x=2)');
      await _frames(t, 50);
      moveraNavigatorKey.currentState!.maybePop();
      _events.add('t=$_t back');
      await _frames(t, 50);
    },
    'Q_payment_nav_pop': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      moveraNavigatorKey.currentState!.maybePop();
      _events.add('t=$_t maybePop (back)');
      await _frames(t, 60);
    },
    'R_sheet_swipe_left': (t) async {
      final s = find.byKey(const ValueKey('home-sheet-surface'));
      final c = t.getRect(s).topCenter + const Offset(80, 40);
      final g = await t.startGesture(c);
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(const Offset(-30, 0));
        await _frame(t, note: i == 1 ? 'sheet swipe' : '');
      }
      await g.up();
      _events.add('t=$_t SWIPE-UP');
      await _frames(t, 70);
    },
    'S_payment_slide_to_account': (t) async {
      await tap(t, home, 1);
      await _frames(t, 70, note: 'settle on Payment');
      await slide(t, page, 1, 3, steps: 15);
      await _frames(t, 80);
    },
  };

  final only = Platform.environment['PROBE_ONLY'];
  for (final e in cases.entries) {
    if (only != null && !only.split(',').contains(e.key)) continue;
    testWidgets(e.key, (t) async {
      await _pumpHome(t, e.key);
      await _frame(t, note: 'start');
      await e.value(t);
      await _end(t, e.key);
      if (Platform.environment['PROBE_EXPECT'] == '1') _expect[e.key]?.call();
    });
  }
}

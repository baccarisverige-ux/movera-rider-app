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
    'page': _bar(t, 'rider-tab-page-bar'),
    'page2': _bar(t, 'rider-tab-page-bar', 1),
    'routeAnimating': _routesAnimating(),
    'maps': find.byType(CustomGoogleMap, skipOffstage: false).evaluate().length,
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
      '${f['t']} | ${s(f['home'])} | ${s(f['page'])} | ${s(f['page2'])} | ${f['routeAnimating']} | ${f['note']}',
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
Map _p(Map f) => f['page'] as Map;
Map _p2(Map f) => f['page2'] as Map;
bool _on(Map b) => b['present'] == true && b['onstage'] == true;

/// Frames where a page's bar is visible somewhere other than the Home bar's
/// place (the bar slides with the page, or two bars show side by side).
int _barNotSteady() => _log.where((f) {
  for (final b in [_p(f), _p2(f)]) {
    if (_on(b) && ((b['barX'] as num) - 58.1).abs() > 1) return true;
  }
  return false;
}).length;

/// The Home bar's lens moves while (or after) a page closes.
double _homeLensTravelAfter(int t) {
  final ps = [
    for (final f in _log)
      if ((f['t'] as int) > t && _on(_hb(f))) (_hb(f)['pos'] as num).toDouble(),
  ];
  if (ps.isEmpty) return 0;
  return ps.map((p) => (p - ps.first).abs()).reduce((a, b) => a > b ? a : b);
}

int _firstPageOnstage({int after = 0}) =>
    _log.firstWhere(
          (f) => (f['t'] as int) > after && _on(_p(f)),
          orElse: () => {'t': 99999},
        )['t']
        as int;

final Map<String, void Function()> _expect = {
  'A_home_tap_payment': () {
    final up = _evAt('TAP-UP');
    expect(
      _firstPageOnstage() - up,
      lessThanOrEqualTo(100),
      reason:
          'iOS: the tab page shows on touch-up; here the lens travels '
          'and the page appears only after the 320 ms openDelay '
          '(liquid_glass_nav.dart:385) plus a 300 ms slide',
    );
    expect(
      _barNotSteady(),
      0,
      reason:
          'the page bar slides in with the page over the Home bar '
          '(double bar): rider_tab_bar_page.dart:107 inside the '
          'RightToLeftTransition (home_map_controls.dart:146-150)',
    );
  },
  'B_home_tap_account': () => expect(
    _barNotSteady(),
    0,
    reason: 'page bar slides with the page (double bar)',
  ),
  'C_home_tap_schedule': () {
    expect(_ev('PUSH').length, 2);
  },
  'D_home_tap_home': () => expect(_ev('PUSH').length, 1),
  'E_payment_tap_account': () {
    final up = _evAt('TAP-UP', 1);
    expect(
      _log.where((f) => (f['t'] as int) > up && _on(_hb(f))).length,
      0,
      reason:
          'Payment -> Account pops Payment and pushes Account '
          '(home_map_controls.dart:134-150): Home and its bar show between '
          'the two pages, its lens glides Payment->Home '
          '(liquid_glass_nav.dart:331-336) while Payment slides out right '
          'and Account slides in from the right',
    );
  },
  'F_payment_tap_home': () {
    final pop = _evAt('POP');
    expect(
      _homeLensTravelAfter(pop - 16),
      lessThan(0.05),
      reason:
          'the lens already slid to Home on the page bar; after the '
          'pop the Home bar lens slides Payment->Home a second time '
          '(liquid_glass_nav.dart:331-336, _pending kept at 1 since the tap)',
    );
  },
  'G_account_tap_payment': () {
    final up = _evAt('TAP-UP', 1);
    expect(
      _log.where((f) => (f['t'] as int) > up && _on(_hb(f))).length,
      0,
      reason: 'Home shows between Account and Payment',
    );
  },
  'H_payment_tap_schedule': () {
    final up = _evAt('TAP-UP', 1);
    expect(
      _homeLensTravelAfter(up),
      lessThan(0.05),
      reason: 'Home lens glides Payment->Home while Schedule opens',
    );
  },
  'I_home_slide_to_payment': () {
    expect(
      _evAt('PUSH', 1) - _evAt('SLIDE-UP'),
      lessThanOrEqualTo(50),
      reason:
          'lens already on Payment at lift; page still waits the '
          '320 ms openDelay (liquid_glass_nav.dart:459-465)',
    );
  },
  'J_home_flick_to_account': () => expect(_barNotSteady(), 0),
  'K_home_slide_back_same': () {
    expect(_ev('PUSH').length, 1);
    expect((_hb(_log.last)['pos'] as num).toDouble(), 0);
  },
  'L_home_slide_off_bar': () => expect(_ev('PUSH').length, 1),
  'L2_home_slide_then_off_bar': () => expect(
    _ev('PUSH').length,
    1,
    reason:
        'finger lifted 300 pt above the bar still opens Payment '
        '(_dragEnd ignores where the finger is: liquid_glass_nav.dart:439-465)',
  ),
  // KNOWN FAILURE until step 5 (Fable 2026-12-04, accepted): tabs open at
  // touch-up, so a second tap 160 ms later lands on the Payment page's bar
  // while it still slides in (Schedule slot): Payment closes and Where-to
  // opens. Step 5 (one still bar, no pushed tab pages) must make it pass:
  // tap Payment, tap Account 160 ms later -> Account selected, Payment's page
  // never the final page, zero route pushes, lens ends on Account without
  // going back through Home. PROBE_STRICT_M=1 checks it now.
  'M_tap_during_animation': () {
    if (Platform.environment['PROBE_STRICT_M'] != '1') {
      markTestSkipped('M: known failure until step 5');
      return;
    }
    expect(_ev('PUSH').length, 2);
    expect((_p(_log.last)['pos'] as num).toDouble(), 3);
  },
  'N_double_tap_payment': () => expect(_ev('PUSH').length, 2),
  'O_tap_while_sheet_moves': () => expect(_ev('PUSH').length, 2),
  'P_payment_system_back_swipe': () {
    final start = _evAt('USER-GESTURE-START');
    final upAt = _evAt('EDGE-UP');
    final moving = _log.where((f) {
      final t = f['t'] as int;
      return t > start &&
          t < upAt &&
          _on(_hb(f)) &&
          ((_hb(f)['pos'] as num) - 1).abs() > 0.02;
    }).length;
    expect(
      moving,
      0,
      reason:
          'Home lens starts gliding to Home while the finger is still '
          'dragging the page (TickerMode on => didChangeDependencies, '
          'liquid_glass_nav.dart:330-336), before the back is decided',
    );
  },
  'P2_payment_edge_swipe_cancelled': () {
    final stop = _evAt('USER-GESTURE-STOP');
    final f = _log.firstWhere((f) => (f['t'] as int) > stop + 32);
    final pos = (_hb(f)['pos'] as num).toDouble();
    expect(
      (pos - pos.round()).abs(),
      lessThan(0.02),
      reason:
          'cancelled swipe-back freezes the hidden Home lens half way '
          '(pos=$pos, touched size) and the next back snaps it in 1 frame',
    );
  },
  'Q_payment_nav_pop': () {
    final pop = _evAt('POP');
    expect(
      _homeLensTravelAfter(pop - 16),
      lessThan(0.05),
      reason: 'Home lens glides Payment->Home after the page closed',
    );
  },
  'R_sheet_swipe_left': () {
    final first = _log.firstWhere((f) => _on(_p(f)));
    final hp = _log.lastWhere((f) => (f['t'] as int) <= (first['t'] as int));
    expect(
      (_hb(hp)['pos'] as num).toDouble(),
      closeTo(1, 0.05),
      reason:
          'sheet swipe opens Payment instantly while the Home bar '
          'still shows Home selected (home_collapsed_sheet.dart:39-40 '
          'calls _openPayment directly, no lens move): the selection '
          'jumps when the page bar slides over',
    );
  },
  'S_payment_slide_to_account': () {
    final up = _evAt('SLIDE-UP');
    expect(
      _log.where((f) => (f['t'] as int) > up && _on(_hb(f))).length,
      0,
      reason: 'Home shows between Payment and Account',
    );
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

  const home = 'home-tab-bar-surface', page = 'rider-tab-page-bar';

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

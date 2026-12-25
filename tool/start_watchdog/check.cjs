// L-RIDER-SAFARI-START, the start watchdog's own browser test (owner 12:04, line 9). It starts the built rider web page
// and forces the engine error the count found in WebKit (a WebAssembly RuntimeError thrown out of a task, as CanvasKit
// does), with or without a drawn page, and checks what the watchdog in web/index.html does:
//   empty_then_drawn  engine error + nothing drawn (Flutter held back on the first load) -> one reload -> drawn
//   drawn_error       engine error after the page is drawn                                 -> no reload
//   return_address    engine error + nothing drawn on an address with a query (?code=)     -> no reload
//   no_storage        engine error + nothing drawn, sessionStorage refused                 -> no reload
//   touch_first       a touch, then engine error + nothing drawn                           -> no reload
//   engine_dead       the drawing engine throws at every frame on the first load, the app runs on -> one reload -> drawn
//   engine_recovers   the drawing engine throws at one frame, then draws                         -> no reload
//   engine_half_dead  it throws at two frames: the intro still draws, Home then never does          -> one reload -> drawn
//   caught_then_empty the engine throws while a text is laid out: Flutter CATCHES it, the page gets no error event;
//                     then no frame is drawn, with an error that is not the engine's (the count's main 1, start 14)
//                                                                                              -> one reload -> drawn
//   layout_once       it throws at one text, once, and the page draws on                          -> no reload
//   empty_twice       engine error + nothing drawn on BOTH loads                           -> exactly one reload, no loop
// After a reload, window.moveraStartWatchdog must say whether the second start drew (worked true / false).
// Usage: node check.cjs <base url ending in /> <chromium|webkit> [case,case]. Exit 1 when a case fails.
const { chromium, webkit } = require('playwright');

const ENGINE_ERROR_AT_MS = 1500;  // the count saw it at 1.3 to 2.2 s in the empty starts
const SETTLE_MS = 20000;          // the watchdog's wait, a second start, and its 10 s verdict for the app

// Drawn = the test's own picture of the page has 20+ colours in its top 70% (empty pages had 1 to 13 in WebKit, drawn
// ones 28+). A picture, not Flutter's canvas read from inside the page: WebKit gives 1 colour there on a drawn page.
// The HTML loading screen alone is not the app.
async function drawnColours(page) {
  if (await page.evaluate(() => !!document.getElementById('movera-boot') || !document.querySelector('flutter-view'))) return 0;
  const shot = (await page.screenshot()).toString('base64');
  return page.evaluate(async src => {
    const img = new Image(); img.src = 'data:image/png;base64,' + src; await img.decode();
    const t = document.createElement('canvas'); t.width = 32; t.height = 32;
    const g = t.getContext('2d');
    g.drawImage(img, 0, 0, 32, 32);
    const d = g.getImageData(0, 0, 32, 22).data, s = new Set();
    for (let i = 0; i < d.length; i += 4) s.add(d[i] + ',' + d[i + 1] + ',' + d[i + 2] + ',' + d[i + 3]);
    return s.size;
  }, shot);
}

async function run(browserType, base, c) {
  const browser = await browserType.launch({ headless: true });
  // locale as the Phase 85 job (batch7-phase85-final-certification.yml): without it the runner's own locale stops the app
  const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: 'en-US' });
  await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
  await context.addInitScript(({ c }) => {
    if (c.noStorage) {
      Object.defineProperty(window, 'sessionStorage', { get() { throw new DOMException('refused', 'SecurityError'); } });
    }
  }, { c });
  // The engine itself fails, as the count saw it: CanvasKit's flush throws out of its wasm, Flutter's view is there.
  if (c.deadFirstLoad || c.failFrames) {
    await context.addInitScript(({ failFrames }) => {
      const first = !sessionStorage.getItem('test_loads');
      sessionStorage.setItem('test_loads', '1');
      if (!first) return;
      let kit, left = failFrames || Infinity;
      Object.defineProperty(window, 'flutterCanvasKit', { configurable: true, get: () => kit, set: k => {
        kit = k;
        const flush = k.Surface.prototype.flush;
        k.Surface.prototype.flush = function () {
          if (left-- > 0) throw new WebAssembly.RuntimeError('Out of bounds memory access');
          return flush.apply(this, arguments);
        };
      } });
    }, c);
  }
  if (c.failLayouts) {
    await context.addInitScript(({ failLayouts, thenEmpty }) => {
      const first = !sessionStorage.getItem('test_loads');
      sessionStorage.setItem('test_loads', '1');
      if (!first) return;
      let kit, left = failLayouts;
      Object.defineProperty(window, 'flutterCanvasKit', { configurable: true, get: () => kit, set: k => {
        kit = k;
        const layout = k.Paragraph.prototype.layout;
        k.Paragraph.prototype.layout = function () {
          if (left-- > 0) throw new WebAssembly.RuntimeError('Out of bounds memory access');
          return layout.apply(this, arguments);
        };
        if (!thenEmpty) return;
        const flush = k.Surface.prototype.flush;
        k.Surface.prototype.flush = function () {
          if (left < 0) throw new Error('Null check operator used on a null value');
          return flush.apply(this, arguments);
        };
      } });
    }, c);
  }
  const page = await context.newPage();
  let documents = 0, bootstraps = 0, pages = 0;
  // The engine error is thrown by a script of the page itself (same origin), as the real one comes out of
  // main.dart.js: WebKit hands a throw from an injected script to listeners only as a muted 'Script error.'.
  await page.route(u => u.pathname === '/' || u.pathname.endsWith('/index.html'), async route => {
    pages++;
    const errorNow = !c.noForcedError && (c.errorEveryLoad || pages === 1);
    const response = await route.fetch();
    let body = await response.text();
    if (errorNow) {
      const at = c.errorAt || ENGINE_ERROR_AT_MS;
      body = body.replace('</head>', `<script>setTimeout(function () { throw new WebAssembly.RuntimeError('Out of bounds memory access'); }, ${at});</script>\n</head>`);
    }
    return route.fulfill({ response, body, headers: Object.assign({}, response.headers(), { 'content-type': 'text/html' }) });
  });
  page.on('request', r => { if (r.resourceType() === 'document') documents++; });
  // Nothing drawn: on the loads named, Flutter's loader is answered with an empty script, so no engine starts.
  await page.route('**/flutter_bootstrap.js', route => {
    bootstraps++;
    const hold = c.holdEveryLoad || (c.holdFirstLoad && bootstraps === 1);
    return hold ? route.fulfill({ status: 200, contentType: 'text/javascript', body: '/* held back by the test */' })
                : route.continue();
  });
  await page.goto(base + (c.query || ''), { waitUntil: 'load', timeout: 60000 });
  if (c.touchAt) { await page.waitForTimeout(c.touchAt); await page.touchscreen.tap(400, 200); }
  await page.waitForTimeout(SETTLE_MS);
  const colours = await drawnColours(page).catch(() => -1);
  const url = page.url();
  const mark = await page.evaluate(() => { try { return sessionStorage.getItem('movera_start_watchdog'); } catch (_) { return 'no storage'; } })
    .catch(() => null);
  const report = await page.evaluate(() => window.moveraStartWatchdog === undefined ? 'none' : window.moveraStartWatchdog)
    .catch(() => 'unreadable');
  await browser.close();
  return { reloads: documents - 1, colours, drawn: colours >= 20, url, mark, report };
}

const CASES = [
  { name: 'empty_then_drawn', holdFirstLoad: true, want: r => r.reloads === 1 && r.drawn && r.report && r.report.worked === true },
  { name: 'drawn_error', errorAt: 9000, want: r => r.reloads === 0 && r.drawn },
  { name: 'return_address', holdFirstLoad: true, query: '?code=abc', want: r => r.reloads === 0 },
  { name: 'no_storage', holdFirstLoad: true, noStorage: true, want: r => r.reloads === 0 },
  { name: 'touch_first', holdFirstLoad: true, touchAt: 500, want: r => r.reloads === 0 },
  { name: 'engine_dead', deadFirstLoad: true, noForcedError: true,
    want: r => r.reloads === 1 && r.drawn && r.report && r.report.worked === true },
  { name: 'engine_half_dead', failFrames: 2, noForcedError: true,
    want: r => r.reloads === 1 && r.drawn && r.report && r.report.worked === true },
  { name: 'engine_recovers', failFrames: 1, noForcedError: true, want: r => r.reloads === 0 && r.drawn },
  { name: 'caught_then_empty', failLayouts: 1, thenEmpty: true, noForcedError: true,
    want: r => r.reloads === 1 && r.drawn && r.report && r.report.worked === true },
  { name: 'layout_once', failLayouts: 1, noForcedError: true, want: r => r.reloads === 0 && r.drawn },
  { name: 'empty_twice', holdEveryLoad: true, errorEveryLoad: true,
    want: r => r.reloads === 1 && r.report && r.report.worked === false },
];

(async () => {
  const [base, family, only] = process.argv.slice(2);
  const type = family === 'webkit' ? webkit : chromium;
  let failed = 0;
  for (const c of CASES.filter(c => !only || only.split(',').includes(c.name))) {
    const r = await run(type, base, c);
    const ok = c.want(r);
    if (!ok) failed++;
    console.log(`${ok ? 'PASS' : 'FAIL'} ${c.name}: reloads ${r.reloads}, drawn ${r.drawn} (${r.colours} colours), ` +
      `address ${r.url.replace(base, '/')}, mark ${r.mark}, for the app ${JSON.stringify(r.report)}`);
  }
  console.log(failed ? `${failed} case(s) failed` : 'all cases passed');
  process.exit(failed ? 1 : 0);
})();

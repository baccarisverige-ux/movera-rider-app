// L-RIDER-SAFARI-START, the start watchdog's diagnosis on the CI runner (release session 13:13): reads only, prints.
// For the built page in the given browser, at 844x390, without any forced hold-back:
//   1. does the page draw at all, and when: a screenshot taken by the test, its colours in the top 70% (the measure
//      the WebKit pictures were read with), at 3, 6, 10, 15 and 20 s;
//   2. at the same moments, the in-page read of Flutter's canvas (what web/index.html's watchdog uses);
//   3. what the canvases are (size, parent, which context they answer to without creating a new one);
//   5. the app's draw counter (window.moveraFramesDrawn) at the same moments, and whether one requested frame
//      (window.moveraRequestFrame) moves it on an idle page;
//   4. what a window 'error' listener (capture) receives when a WebAssembly.RuntimeError is thrown out of a task:
//      e.error, its String(), e.message, and whether the watchdog's own test /RuntimeError|.../ matches.
// Usage: node diag.cjs <base url ending in /> <chromium|webkit>
const { chromium, webkit } = require('playwright');

(async () => {
  const [base, family] = process.argv.slice(2);
  const browser = await (family === 'webkit' ? webkit : chromium).launch({ headless: true });
  console.log('browser', family, browser.version());
  const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: 'en-US' });
  await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
  await context.addInitScript(() => {
    window.__diag = { errors: [] };
    window.addEventListener('error', e => {
      const x = e.error;
      let str = null; try { str = String(x); } catch (_) { str = '?'; }
      window.__diag.errors.push({ message: String(e.message), hasError: !!x, string: str,
        name: x && x.name, isWasm: typeof WebAssembly !== 'undefined' && x instanceof WebAssembly.RuntimeError,
        matches: /RuntimeError|Out of bounds memory access|Unreachable code|call_indirect/.test(String((x && x.dartException) || x || e.message || '')) });
    }, true);
  });
  const page = await context.newPage();
  // The forced error from a script of the page itself (same origin; an injected throw is muted in WebKit).
  await page.route(u => u.pathname === '/' || u.pathname.endsWith('/index.html'), async route => {
    const response = await route.fetch();
    const body = (await response.text()).replace('</head>',
      "<script>setTimeout(function () { throw new WebAssembly.RuntimeError('Out of bounds memory access'); }, 25000);</script>\n</head>");
    return route.fulfill({ response, body });
  });
  page.on('console', m => { if (m.type() === 'error') console.log('console error:', m.text().slice(0, 200)); });
  page.on('pageerror', e => console.log('pageerror:', String(e).slice(0, 200)));
  const t0 = Date.now();
  await page.goto(base, { waitUntil: 'load', timeout: 60000 });
  console.log('load ms', Date.now() - t0);
  const coloursOf = async b64 => page.evaluate(async src => {
    const img = new Image(); img.src = 'data:image/png;base64,' + src; await img.decode();
    const t = document.createElement('canvas'); t.width = 32; t.height = 32; const g = t.getContext('2d');
    g.drawImage(img, 0, 0, 32, 32); const d = g.getImageData(0, 0, 32, 22).data, s = new Set();
    for (let i = 0; i < d.length; i += 4) s.add(d[i] + ',' + d[i + 1] + ',' + d[i + 2] + ',' + d[i + 3]);
    return s.size;
  }, b64);
  const inPage = () => page.evaluate(() => {
    const all = [];
    const walk = n => { if (!n) return; if (n.tagName === 'CANVAS') all.push(n); if (n.shadowRoot) walk(n.shadowRoot);
      for (const c of n.children || []) walk(c); };
    walk(document.documentElement);
    return all.map(cv => {
      let colours = null;
      try {
        const t = document.createElement('canvas'); t.width = 32; t.height = 32; const g = t.getContext('2d');
        g.drawImage(cv, 0, 0, 32, 32); const d = g.getImageData(0, 0, 32, 22).data, s = new Set();
        for (let i = 0; i < d.length; i += 4) s.add(d[i] + ',' + d[i + 1] + ',' + d[i + 2] + ',' + d[i + 3]);
        colours = s.size;
      } catch (e) { colours = 'error ' + e; }
      return { w: cv.width, h: cv.height, cssW: cv.style.width, parent: cv.parentNode && (cv.parentNode.tagName || 'shadow'),
        inDocument: cv.isConnected, colours };
    });
  });
  for (const at of [3000, 6000, 10000, 15000, 20000]) {
    const wait = at - (Date.now() - t0);
    if (wait > 0) await page.waitForTimeout(wait);
    const shot = (await page.screenshot()).toString('base64');
    const frames = await page.evaluate(() => [window.moveraFramesDrawn, window.moveraLastDrawnAt]);
    console.log(`at ${at} ms: screenshot colours ${await coloursOf(shot)}; framesDrawn ${frames[0]} lastDrawnAt ${frames[1]}; ` +
      `in-page canvases ${JSON.stringify(await inPage())}`);
  }
  // The idle page draws nothing new; one requested frame must move the counter (the watchdog's question).
  for (let k = 1; k <= 3; k++) {
    const before = await page.evaluate(() => window.moveraFramesDrawn);
    const asked = await page.evaluate(() => typeof window.moveraRequestFrame === 'function' && (window.moveraRequestFrame(), true));
    await page.waitForTimeout(1000);
    const after = await page.evaluate(() => window.moveraFramesDrawn);
    console.log(`request ${k}: asked ${asked}, framesDrawn ${before} -> ${after}`);
  }
  await page.waitForTimeout(Math.max(0, 27000 - (Date.now() - t0)));
  console.log('error listener saw:', JSON.stringify(await page.evaluate(() => window.__diag.errors)));
  const flt = await page.evaluate(() => ({
    flutterView: !!document.querySelector('flutter-view'), glassPane: !!document.querySelector('flt-glass-pane'),
    sceneHost: !!document.querySelector('flt-scene-host'), canvasContainers: document.querySelectorAll('flt-canvas-container').length,
  }));
  console.log('flutter dom:', JSON.stringify(flt));
  await page.screenshot({ path: `diag-${family}.png` });
  await browser.close();
})();

// L-RIDER-SAFARI-START measurement (Q112, leading session): starts a built rider web page N times, each in a fresh
// browser page, and writes one JSON line per start:
//   surface (yes/no, ms), content drawn (yes/no, ms), every page error (type, message, stack), the 'boot.step_failed <step>' lines
//   (the repair) and the BOOT_FAIL line the measured build prints (the error that stopped the boot), and whether one tap
//   changes the page (it works) or not. A start whose page process crashed ('crashed') or froze (a step over its
//   time, 'frozen') is written as such and the count goes on; a dead browser is started again, and a new one every
//   10 starts. Second count (session A 11:12): from before the page loads, the window 'error' and 'unhandledrejection'
//   events with what is inside (dartException text and its stack), 'webglcontextlost' on any canvas, whether
//   requestAnimationFrame still runs at the end, the first 20 console lines of any type, and the browser version.
// Usage: node count.cjs <base url> <starts> <browser> <width> <height> <out.jsonl>
const { chromium, webkit } = require('playwright');
const fs = require('node:fs');
const crypto = require('node:crypto');

(async () => {
  const [base, startsArg, family, w, h, out] = process.argv.slice(2);
  const width = Number(w), height = Number(h), starts = Number(startsArg);
  const launch = () => (family === 'webkit' ? webkit : chromium).launch({ headless: true });
  let browser = await launch();
  console.log('browser', family, browser.version());
  // Never wait for ever on a dead page: a step that does not end in its time counts as frozen.
  const within = (ms, p) => Promise.race([p, new Promise((_, no) => setTimeout(() => no(new Error('frozen: over ' + ms + ' ms')), ms))]);
  const hash = buf => crypto.createHash('sha1').update(buf).digest('hex');
  for (let i = 1; i <= starts; i++) {
    if (!browser.isConnected() || (i > 1 && (i - 1) % 10 === 0)) {  // a new browser every 10 starts
      try { await within(15000, browser.close()); } catch (_) {}
      browser = await launch();
    }
    const browserVersion = browser.version();
    const context = await browser.newContext({
      viewport: { width, height }, deviceScaleFactor: 1, isMobile: width < 768, hasTouch: true,
      locale: 'en-US', geolocation: { latitude: 59.33258, longitude: 18.0649 }, permissions: ['geolocation'],
    });
    await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
    await context.addInitScript(() => {
      const w = window;
      const c = w.__count = { events: [], glLost: 0, raf: 0, rafAtFirstError: null };
      const text = v => { try { return v === undefined || v === null ? null : String(v).slice(0, 3000); } catch (_) { return '?'; } };
      const inside = x => ({
        dart: text(x?.dartException), dartStack: text(x?.dartException?.$thrownJsError?.stack),
        string: text(x), stack: text(x?.stack),
      });
      const note = (kind, extra) => {
        if (c.rafAtFirstError === null) c.rafAtFirstError = c.raf;
        if (c.events.length < 10) c.events.push(Object.assign({ kind, atMs: Math.round(performance.now()) }, extra));
      };
      w.addEventListener('error', e => note('error', Object.assign({
        message: text(e.message), at: text(e.filename) + ':' + e.lineno + ':' + e.colno,
        target: e.target && e.target !== w ? text(e.target.tagName) : null,
      }, inside(e.error))), true);
      w.addEventListener('unhandledrejection', e => note('unhandledrejection', inside(e.reason)));
      document.addEventListener('webglcontextlost', () => { c.glLost++; }, true);
      const tick = () => { c.raf++; requestAnimationFrame(tick); };
      requestAnimationFrame(tick);
    });
    const page = await context.newPage();
    let crashed = false;
    page.on('crash', () => { crashed = true; });
    const errors = [], bootFail = [], consoleErrors = [], failedRequests = [], consoleFirst = [];
    page.on('pageerror', e => errors.push({ type: e?.name || typeof e, message: e?.message ?? String(e),
      stack: String(e?.stack || '').split('\n').slice(0, 12).join('\n') }));
    page.on('console', m => {
      if (consoleFirst.length < 20) consoleFirst.push(m.type() + ': ' + m.text().slice(0, 500));
      if (/^(BOOT_FAIL|ZONE_ERROR|FLUTTER_ERROR|START_JOB|boot\.step_failed )/.test(m.text())) bootFail.push(m.text().slice(0, 4000));
      if (m.type() === 'error' && consoleErrors.length < 10) consoleErrors.push(m.text().slice(0, 1000));  // as phase85 :176-184 (all, not only fatal)
    });
    page.on('requestfailed', r => failedRequests.push({ url: r.url().slice(0, 300), failure: r.failure()?.errorText || '' }));
    const t0 = Date.now();
    let surfaceMs = null, contentMs = null, tapChanged = null, stillBeforeTap = null, note = '';
    try {
      await page.goto(base + (base.includes('?') ? '&' : '?') + 'count=' + i, { waitUntil: 'networkidle', timeout: 120000 }  /* as phase85 :187 */);
      let first = null;
      while (Date.now() - t0 < 20000) {
        if (surfaceMs === null && await within(15000, page.evaluate(() =>
          !!document.querySelector('flutter-view') || !!document.querySelector('flt-glass-pane')))) surfaceMs = Date.now() - t0;
        if (surfaceMs !== null) {
          const shot = await page.screenshot({ timeout: 15000 });
          if (first === null) first = shot.length;
          if (shot.length > 20000) { contentMs = Date.now() - t0; break; }  // one colour compresses far below this
        }
        await page.waitForTimeout(250);
      }
      // One tap low on the page (Home's search field / tab bar), then: did the page change?
      await page.waitForTimeout(1500);
      // Two pictures before the tap: if they differ, the page was still moving and "tap changed" means little.
      const before1 = hash(await page.screenshot({ timeout: 15000 }));
      await page.waitForTimeout(1000);
      const before = hash(await page.screenshot({ timeout: 15000 }));
      stillBeforeTap = before1 === before;
      await page.touchscreen.tap(Math.round(width / 2), Math.round(height * 0.84));
      await page.waitForTimeout(1500);
      tapChanged = hash(await page.screenshot({ timeout: 15000 })) !== before;
    } catch (e) {
      note = String(e).slice(0, 300);
    }
    // What the page saw inside, and whether its frames still run (two reads half a second apart).
    let inside = null, rafRunning = null;
    if (!crashed) {
      try {
        const a = await within(5000, page.evaluate(() => window.__count && window.__count.raf));
        await page.waitForTimeout(500);
        inside = await within(5000, page.evaluate(() => window.__count));
        rafRunning = inside ? inside.raf > a : null;
      } catch (e) {
        note = (note ? note + ' | ' : '') + 'inside: ' + String(e).slice(0, 200);
      }
    }
    const frozen = /frozen|Timeout/.test(note);
    if (!crashed && (i === 1 || contentMs === null || errors.length || bootFail.length || tapChanged === false)) {  // start 1: what the page shows
      try {
        await within(20000, page.screenshot({ path: out.replace(/\.jsonl$/, '') + `-start-${i}.png`, timeout: 15000 }));
      } catch (e) {
        note = (note ? note + ' | ' : '') + 'picture: ' + String(e).slice(0, 200);
      }
    }
    fs.appendFileSync(out, JSON.stringify({ start: i, surface: surfaceMs !== null, surfaceMs,
      content: contentMs !== null, contentMs, crashed, frozen, browserVersion,
      events: inside ? inside.events : null, glLost: inside ? inside.glLost : null, rafRunning,
      rafAtFirstError: inside ? inside.rafAtFirstError : null, consoleFirst, stillBeforeTap, tapChanged, errors, bootFail, consoleErrors, failedRequests, note }) + '\n');
    console.log(i, surfaceMs, contentMs, tapChanged, errors.length, bootFail.length, crashed ? 'CRASHED' : '', frozen ? 'FROZEN' : '');
    try { await within(15000, context.close()); } catch (_) { try { await browser.close(); } catch (_) {} }
  }
  try { await within(15000, browser.close()); } catch (_) {}
})();

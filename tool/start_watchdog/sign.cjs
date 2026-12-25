// L-RIDER-SAFARI-START: the drawn sign ALONE (owner, release session 13:41): a drawn page must count as drawn, every
// time, in this engine. N fresh starts at 844x390 (locale en-US as phase85). For each: wait until the page is drawn
// (the loading screen is gone, Flutter's view is there, and the test's own screenshot has 20+ colours in its top 70%),
// then ask the
// watchdog's own question (window.moveraDrawnNow): it must say drawn within its 3 s.
// Usage: node sign.cjs <base url ending in /> <chromium|webkit> <starts> [diag]. Exit 1 unless every start is drawn and
// reads drawn; an empty start or a crashed page process is counted and turns the run red. With 'diag' (prints only, exit 0): per drawn start, the animation-frame ticks in the 3 s after the request and
// the counter at 3, 6 and 10 s, to tell a late report (the counter moves later) from no frame at all.
const { chromium, webkit } = require('playwright');

(async () => {
  const [base, family, startsArg, mode] = process.argv.slice(2);
  const diag = mode === 'diag';
  let late = 0, never = 0;
  const starts = Number(startsArg || 20);
  const type = family === 'webkit' ? webkit : chromium;
  let reloaded = 0, drawnStarts = 0, readDrawn = 0, notDrawn = 0, crashed = 0;
  for (let i = 1; i <= starts; i++) {
    const browser = await type.launch({ headless: true });
    try {
    const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: 'en-US' });
    await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
    const page = await context.newPage();
    let engineErrors = 0;
    page.on('pageerror', e => { if (/RuntimeError|Out of bounds memory access|Unreachable code|call_indirect/i.test(String(e))) engineErrors++; });
    // What an empty start said: the errors the page got, and what Flutter caught and only printed. Printed when not drawn.
    const said = [];
    page.on('pageerror', e => said.push('page error: ' + (String(e) + ' ' + String(e && e.stack || '')).replace(/\s+/g, ' ').slice(0, 300)));
    page.on('console', m => said.push(m.type() + ': ' + m.text().replace(/\s+/g, ' ').slice(0, 200)));
    page.on('crash', () => said.push('the page process crashed'));
    // The plain address, as a rider opens it: there the watchdog may act on a real engine failure.
    await page.goto(base, { waitUntil: 'load', timeout: 60000 });
    let colours = 0;
    const t0 = Date.now();
    while (Date.now() - t0 < 30000) {
     try {
      const shot = (await page.screenshot()).toString('base64');
      colours = await page.evaluate(async src => {
        const img = new Image(); img.src = 'data:image/png;base64,' + src; await img.decode();
        const t = document.createElement('canvas'); t.width = 32; t.height = 32; const g = t.getContext('2d');
        g.drawImage(img, 0, 0, 32, 32); const d = g.getImageData(0, 0, 32, 22).data, s = new Set();
        for (let k = 0; k < d.length; k += 4) s.add(d[k] + ',' + d[k + 1] + ',' + d[k + 2] + ',' + d[k + 3]);
        return s.size;
      }, shot);
      const app = await page.evaluate(() => !document.getElementById('movera-boot') && !!document.querySelector('flutter-view'));
      if (app && colours >= 20) break;
      colours = app ? colours : 0;  // the HTML loading screen alone is not the app drawn
      await page.waitForTimeout(500);
     } catch (e) {
      // The page reloaded under the question (the watchdog): ask the new page. Anything else is thrown on.
      if (!/context was destroyed|navigat/i.test(String(e))) throw e;
      colours = 0;
     }
    }
    const mark = await page.evaluate(() => sessionStorage.getItem('movera_start_watchdog'));
    if (engineErrors || mark) console.log(`start ${i}: REAL engine failure, ${engineErrors} engine errors, watchdog mark ${mark}, ${colours} colours`);
    if (mark) reloaded++;
    if (colours < 20) { console.log(`start ${i}: page not drawn in 30 s (${colours} colours), not counted`); notDrawn++;
      console.log(`  frames counted ${await page.evaluate(() => String(window.moveraFramesDrawn)).catch(() => 'no answer')}, said ${said.length}: ${JSON.stringify([...new Set(said)].slice(0, 25))}`);
      await browser.close(); continue; }
    drawnStarts++;
    await page.waitForTimeout(2000);  // let the start settle, as an idle page
    const r = await page.evaluate(async diag => {
      if (typeof window.moveraRequestFrame !== 'function') return { sign: false };
      const before = window.moveraFramesDrawn;
      if (diag) {
        let ticks = 0, on = true;
        const tick = () => { if (!on) return; ticks++; requestAnimationFrame(tick); };
        requestAnimationFrame(tick);
        window.moveraRequestFrame();
        const at = {};
        const t = Date.now();
        let firstMs = null;
        while (Date.now() - t < 10000) {
          await new Promise(ok => setTimeout(ok, 100));
          const ms = Date.now() - t;
          if (firstMs === null && window.moveraFramesDrawn > before) firstMs = ms;
          if (ms >= 3000 && at.c3 === undefined) { at.c3 = window.moveraFramesDrawn; at.ticks3s = ticks; }
          if (ms >= 6000 && at.c6 === undefined) at.c6 = window.moveraFramesDrawn;
        }
        on = false;
        at.c10 = window.moveraFramesDrawn;
        return { sign: true, before, after: at.c3, ms: firstMs !== null && firstMs <= 3000 ? firstMs : null, firstMs, ...at };
      }
      const t = Date.now();
      // The question web/index.html itself asks (up to 3 s), not a copy of it.
      const drawn = await new Promise(ok => window.moveraDrawnNow(ok));
      return { sign: true, before, after: window.moveraFramesDrawn, ms: drawn ? Date.now() - t : null };
    }, diag);
    const ok = r.sign && r.ms !== null;
    if (ok) readDrawn++;
    else if (diag && r.firstMs !== null) late++;
    else if (diag) never++;
    console.log(`start ${i}: drawn (${colours} colours), sign ${ok ? 'DRAWN' : 'NOT DRAWN'} ${JSON.stringify(r)}`);
    } catch (e) {
      // The browser's page process died: counted (the run is red), and the other starts are still measured.
      if (!/crashed/i.test(String(e))) throw e;
      crashed++;
      console.log(`start ${i}: the page process CRASHED: ${String(e).split('\n')[0]}`);
    }
    await browser.close();
  }
  console.log(`${family}: ${readDrawn} of ${drawnStarts} drawn starts read as drawn (${notDrawn} not drawn and ${crashed} crashed, not counted; ${reloaded} reloaded by the watchdog)`);
  if (diag) {
    console.log(`${family} diag: within 3 s ${readDrawn}, late report (moved after 3 s) ${late}, no frame in 10 s ${never}`);
    process.exit(0);
  }
  process.exit(drawnStarts > 0 && readDrawn === drawnStarts && notDrawn === 0 && crashed === 0 ? 0 : 1);
})();

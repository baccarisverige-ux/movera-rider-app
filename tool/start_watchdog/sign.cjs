// L-RIDER-SAFARI-START: the drawn sign ALONE (owner, release session 13:41): a drawn page must count as drawn, every
// time, in this engine. N fresh starts at 844x390 (locale en-US as phase85). For each: wait until the page is drawn
// (the loading screen is gone, Flutter's view is there, and the test's own screenshot has 20+ colours in its top 70%),
// then ask the app for one frame
// (window.moveraRequestFrame) and check that window.moveraFramesDrawn moves within 3 s (the watchdog's wait).
// Usage: node sign.cjs <base url ending in /> <chromium|webkit> <starts>. Exit 1 unless every drawn start reads drawn.
const { chromium, webkit } = require('playwright');

(async () => {
  const [base, family, startsArg] = process.argv.slice(2);
  const starts = Number(startsArg || 20);
  const type = family === 'webkit' ? webkit : chromium;
  let drawnStarts = 0, readDrawn = 0, notDrawn = 0;
  for (let i = 1; i <= starts; i++) {
    const browser = await type.launch({ headless: true });
    const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: 'en-US' });
    await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
    const page = await context.newPage();
    await page.goto(base + '?sign=' + i, { waitUntil: 'load', timeout: 60000 });
    let colours = 0;
    const t0 = Date.now();
    while (Date.now() - t0 < 30000) {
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
    }
    if (colours < 20) { console.log(`start ${i}: page not drawn in 30 s (${colours} colours), not counted`); notDrawn++; await browser.close(); continue; }
    drawnStarts++;
    await page.waitForTimeout(2000);  // let the start settle, as an idle page
    const r = await page.evaluate(async () => {
      if (typeof window.moveraRequestFrame !== 'function') return { sign: false };
      const before = window.moveraFramesDrawn;
      window.moveraRequestFrame();
      const t = Date.now();
      while (Date.now() - t < 3000) {
        await new Promise(ok => setTimeout(ok, 100));
        if (window.moveraFramesDrawn > before) return { sign: true, before, after: window.moveraFramesDrawn, ms: Date.now() - t };
      }
      return { sign: true, before, after: window.moveraFramesDrawn, ms: null };
    });
    const ok = r.sign && r.ms !== null;
    if (ok) readDrawn++;
    console.log(`start ${i}: drawn (${colours} colours), sign ${ok ? 'DRAWN' : 'NOT DRAWN'} ${JSON.stringify(r)}`);
    await browser.close();
  }
  console.log(`${family}: ${readDrawn} of ${drawnStarts} drawn starts read as drawn (${notDrawn} not drawn, not counted)`);
  process.exit(drawnStarts > 0 && readDrawn === drawnStarts && notDrawn === 0 ? 0 : 1);
})();

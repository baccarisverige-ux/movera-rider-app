// L-RIDER-SAFARI-START: Flutter hands on a drawn frame's timing only when more than 100 ms passed since the last one
// (frame_timing_recorder.dart, submitTimings). A frame that falls in that gap is drawn but told only with the next
// frame, and an idle page has no next frame. So a drawn page must read as drawn also when the question comes right
// after a report. N questions on a drawn page, each asked the moment the counter moved.
// Usage: node gap.cjs <base url ending in /> <chromium|webkit> <questions>. Exit 1 unless every one reads drawn.
const { chromium, webkit } = require('playwright');

(async () => {
  const [base, family, asked] = process.argv.slice(2);
  const browser = await (family === 'webkit' ? webkit : chromium).launch({ headless: true });
  const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: 'en-US' });
  await context.addInitScript(() => localStorage.setItem('flutter.movera_app_language', '"en"'));
  const page = await context.newPage();
  await page.goto(base, { waitUntil: 'load', timeout: 60000 });
  await page.waitForFunction(() => window.moveraFramesDrawn > 0 && !document.getElementById('movera-boot'), null, { timeout: 60000 });
  await page.waitForTimeout(10000);  // idle: no frame of its own comes to help
  const r = await page.evaluate(async asked => {
    const sleep = ms => new Promise(ok => setTimeout(ok, ms));
    // The watchdog's own question; before it existed: one requested frame, 3 s.
    const drawn = window.moveraDrawnNow || (async () => {
      const before = window.moveraFramesDrawn;
      window.moveraRequestFrame();
      await sleep(3000);
      return window.moveraFramesDrawn > before;
    });
    let yes = 0;
    for (let i = 0; i < asked; i++) {
      const at = window.moveraFramesDrawn;
      window.moveraRequestFrame();
      const t = Date.now();
      while (window.moveraFramesDrawn === at && Date.now() - t < 3000) await sleep(5);
      if (await new Promise(ok => { const p = drawn(ok); if (p && p.then) p.then(ok); })) yes++;
      await sleep(300);
    }
    return yes;
  }, Number(asked || 10));
  await browser.close();
  console.log(`${family}: ${r} of ${asked || 10} questions right after a report read as drawn`);
  process.exit(r === Number(asked || 10) ? 0 : 1);
})();

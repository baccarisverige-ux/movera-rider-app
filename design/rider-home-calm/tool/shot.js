// Screenshots of the two mockup pages (Playwright, Chromium), 402 x 874 pt at 3x.
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const out = process.argv[2];
  const b = await chromium.launch();
  const pg = await b.newPage({ viewport: { width: 402, height: 874 }, deviceScaleFactor: 3 });
  for (const n of process.argv.slice(3)) {
    await pg.goto('file://' + path.join(out, `menu_${n}.html`));
    await pg.waitForTimeout(500);
    await pg.screenshot({ path: path.join(out, `menu_${n}_402x874@3x.png`) });
  }
  await b.close();
})();

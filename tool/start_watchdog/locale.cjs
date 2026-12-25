// L-RIDER-LOCALE-START: the built rider web page must open whatever language codes the browser gives. Each case is a
// fresh page with navigator.languages set as named; it opens when Flutter's view is there and nothing was thrown.
// Usage: node locale.cjs <base url ending in /> <chromium|webkit>. Exit 1 when a case fails.
const { chromium, webkit } = require('playwright');

const CASES = [
  // Codes the engine cannot read, and what it must be given instead.
  [['en-US@posix'], ['en-US']], [['C'], []], [['sv_SE'], ['sv-SE']], [['sv-SE', 'fr_FR'], ['sv-SE', 'fr-FR']],
  // Good ones: given on as they are.
  [['en-US'], ['en-US']], [['sv-SE', 'en'], ['sv-SE', 'en']], [['fr-TN'], ['fr-TN']], [[], []],
];

(async () => {
  const [base, family] = process.argv.slice(2);
  const browser = await (family === 'webkit' ? webkit : chromium).launch({ headless: true });
  console.log('browser', family, browser.version());
  let failed = 0;
  for (const [given, want] of CASES) {
    const context = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: 'en-US' });
    await context.addInitScript(list => {
      Object.defineProperty(navigator, 'languages', { get: () => list, configurable: true });
    }, given);
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', e => errors.push(String(e).split('\n')[0]));
    await page.goto(base, { waitUntil: 'load', timeout: 60000 });
    const opened = await page.waitForSelector('flutter-view', { state: 'attached', timeout: 30000 }).then(() => true, () => false);
    const read = await page.evaluate(() => Array.from(navigator.languages));
    const ok = opened && errors.length === 0 && JSON.stringify(read) === JSON.stringify(want);
    if (!ok) failed++;
    console.log(`${ok ? 'PASS' : 'FAIL'} ${JSON.stringify(given)}: opened ${opened}, the engine reads ${JSON.stringify(read)}` +
      (errors.length ? `, thrown: ${errors[0]}` : ''));
    await context.close();
  }
  await browser.close();
  console.log(failed ? `${failed} case(s) failed` : 'all cases passed');
  process.exit(failed ? 1 : 0);
})();

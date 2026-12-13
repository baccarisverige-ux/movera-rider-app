// MAP-STYLE step 1: screenshots of each preset (A, B, C, D) at Stockholm z14,
// Paris z14 and the world z2 (D also Södertälje z12 and a 3D street view),
// into shots/ (402x874, deviceScaleFactor 2).
//
//   node design/map-style/make_shots.cjs
//
// Serves this folder on localhost. Tiles and fonts come from OpenFreeMap.
// MapLibre comes from unpkg as the page says; where unpkg is not reachable,
// set MAPLIBRE_DIR to an unpacked maplibre-gl@4.7.1 package (its dist/ is
// served in unpkg's place; same version).
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const here = __dirname;
const types = { '.html': 'text/html', '.json': 'application/json', '.js': 'text/javascript', '.css': 'text/css' };

const server = http.createServer((req, res) => {
  const file = path.join(here, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  if (!file.startsWith(here) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404); res.end(); return;
  }
  res.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});

(async () => {
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  const port = server.address().port;
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const context = await browser.newContext({ viewport: { width: 402, height: 874 }, deviceScaleFactor: 2 });
  const local = process.env.MAPLIBRE_DIR;
  if (local) {
    await context.route('https://unpkg.com/maplibre-gl@4.7.1/dist/**', (route) => {
      const name = route.request().url().split('/dist/')[1];
      route.fulfill({ path: path.join(local, 'dist', name) });
    });
  }
  fs.mkdirSync(path.join(here, 'shots'), { recursive: true });
  const shots = [];
  const jobs = [];
  for (const variant of ['A', 'B', 'C', 'D']) {
    const views = variant === 'D'
      ? [['stockholm', 'stockholm_z14', 'sv'], ['sodertalje', 'sodertalje_z12', 'sv'],
         ['paris', 'paris_z14', 'fr'], ['world', 'world_z2', 'en']]
      : [['stockholm', 'stockholm_z14', 'sv'], ['paris', 'paris_z14', 'fr'], ['world', 'world_z2', 'en']];
    for (const [view, label, lang] of views) {
      jobs.push([`${variant}_${label}`, `index.html?variant=${variant}&view=${view}&lang=${lang}&shot=1`]);
    }
  }
  // D with 3D buildings, tilted 45 degrees, at street zoom over Gamla stan.
  jobs.push(['D_stockholm_z16_3d', 'index.html?lang=sv&shot=1#' + new URLSearchParams({
    s: JSON.stringify({ p: 'D', b3d: true }), lang: 'sv', m: '18.0700,59.3245,16' })]);
  for (const [name, url] of jobs) {
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
    await page.goto(`http://127.0.0.1:${port}/${url}`);
    await page.waitForFunction(() => window.__moveraReady === true, null, { timeout: 90000 });
    await page.waitForTimeout(2000);
    const out = path.join(here, 'shots', `${name}.png`);
    await page.screenshot({ path: out });
    shots.push(path.relative(process.cwd(), out));
    if (errors.length) console.log(`${name}:`, errors.join(' | '));
    await page.close();
  }
  await browser.close();
  server.close();
  console.log(shots.join('\n'));
})().catch((e) => { console.error(e); process.exit(1); });

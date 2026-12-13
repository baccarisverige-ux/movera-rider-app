// MAP-STYLE step 1: screenshots of each preset (A, B, C, D) at Stockholm z14,
// Paris z14 and the world z2 (D also Södertälje z12 and a 3D street view),
// into shots/ (402x874, deviceScaleFactor 2).
//
//   node design/map-style/make_shots.cjs
//
// Serves this folder on localhost. Tiles and fonts come from OpenFreeMap.
// MapLibre comes from unpkg as the page says; where unpkg is not reachable,
// set MAPLIBRE_DIR to an unpacked maplibre-gl@5.24.0 package (its dist/ is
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
    await context.route('https://unpkg.com/maplibre-gl@5.24.0/dist/**', (route) => {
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
  // A design in the link, as the page's "Copy link" writes it (#z=: deflate + base64url).
  const link = (design, m, lang) => '#' + new URLSearchParams({
    z: require('zlib').deflateRawSync(Buffer.from(JSON.stringify(design))).toString('base64url'), lang, m });
  // D with 3D buildings, tilted 45 degrees, at street zoom over Gamla stan.
  jobs.push(['D_stockholm_z16_3d', 'index.html?lang=sv&shot=1' + link({ p: 'D', g: { b3d: true } }, '18.0700,59.3245,16,45,0', 'sv')]);
  // D in 3D with landmarks (taller than 40 m) and colour from height, over Norrmalm.
  jobs.push(['D_stockholm_z15_3d_landmarks', 'index.html?lang=sv&shot=1' +
    link({ p: 'D', g: { b3d: true, lm: true, lmh: 40, bhc: true } }, '18.0600,59.3350,15.6,65,30', 'sv')]);
  // D with 3D terrain, hillshade and sky over the Mont Blanc massif.
  jobs.push(['D_chamonix_terrain', 'index.html?lang=fr&shot=1' +
    link({ p: 'D', g: { terrain: true, hs: true } }, '6.8000,45.8500,10.5,60,20', 'fr')]);
  // E (navigation look), in Swedish, flat, as in the owner's top-down reference screenshots.
  for (const [label, m] of [['nykvarn_z12', '17.4312,59.1772,12,0,0'], ['nykvarn_centre_z16', '17.4312,59.1772,16,0,0'],
    ['e20_almnas_z16', '17.5259,59.1859,16,0,0'], ['sodertalje_z13', '17.6250,59.1950,13,0,0'],
    ['sodertalje_centre_z17', '17.6262,59.1962,17,0,0'], ['malardalen_z7', '17.0000,59.4000,7,0,0']]) {
    jobs.push([`E_${label}`, 'index.html?lang=sv&shot=1' + link({ p: 'E' }, m, 'sv')]);
  }
  // ONLY=E_ node make_shots.cjs: just the shots whose name starts with E_.
  const only = process.env.ONLY;
  for (const [name, url] of jobs.filter(([n]) => !only || n.startsWith(only))) {
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
    await page.goto(`http://127.0.0.1:${port}/${url}`);
    await page.waitForFunction(() => window.__moveraReady === true, null, { timeout: 90000 });
    await page.waitForTimeout(2000);
    for (let i = 0; i < 40 && !(await page.evaluate(() => map.loaded() && map.areTilesLoaded())); i++) await page.waitForTimeout(500);
    await page.waitForTimeout(1000);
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

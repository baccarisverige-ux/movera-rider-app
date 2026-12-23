// Runs web/rider_map_camera.js against a fake Google map and prints, as
// JSON, what the page did to Google's own logo and legal text. The boxes are
// laid out as Maps JavaScript 3.66 does it (read from the live page).
//
// node rider_map_legal_harness.js <rider_map_camera.js>
'use strict';
const fs = require('fs');
const vm = require('vm');

class FakeMap {
  constructor(div, options = {}) { this.options = options; }
  setOptions() {} setCenter() {} setZoom() {} setHeading() {} setTilt() {}
  getCenter() { return {lat: () => 0, lng: () => 0}; }
  getZoom() { return 15; } getHeading() { return 0; } getTilt() { return 0; }
  getRenderingType() { return 'RASTER'; } moveCamera() {}
}
// A page element that writes down every style that is set on it.
const box = (props = {}) => {
  const set = {};
  const style = {...(props.style || {}),
    setProperty(name, value) { set[name] = value; },
    removeProperty(name) { delete set[name]; }};
  return {offsetLeft: 0, offsetWidth: 0, offsetHeight: 0, parentElement: null,
    ...props, set, style};
};
// Google's part of a map `width` x 844: the logo (66 x 26, 5 from the left)
// and the line of legal text (`textWidth` x 14) in the lower corners.
const google = (width = 390, textWidth = 259) => {
  const gm = box({offsetHeight: 844});
  const corner = () => box({parentElement: gm});
  const at = {position: 'absolute', bottom: '0px'};
  const logo = box({parentElement: corner(), style: at,
    offsetLeft: 5, offsetWidth: 66, offsetHeight: 26});
  const link = box({parentElement: logo, href: 'https://maps.google.com/maps?x'});
  const img = box({parentElement: link});
  const text = box({parentElement: corner(), style: at,
    offsetLeft: width - textWidth, offsetWidth: textWidth, offsetHeight: 14});
  const words = box({parentElement: text});
  gm.querySelector = selector => ({
    'a[href*="maps.google."] img': img, '.gm-style-cc': words})[selector] ?? null;
  return {gm, logo, link, img, text, words};
};
const element = id => ({
  id, isConnected: true, style: {}, gm: null,
  addEventListener() {}, appendChild() {}, remove() {},
  querySelector(selector) { return selector === '.gm-style' ? this.gm : null; },
  querySelectorAll: () => [], replaceChildren() {},
});
const watchers = [];
class Watch {
  constructor(callback) { this.callback = callback; this.on = false; watchers.push(this); }
  observe(target) { this.on = true; this.target = target; } disconnect() { this.on = false; }
}
// The script comes in late, as on the page: the layer waits for its signal.
const page = new EventTarget();
const sdk = {maps: {Map: FakeMap,
    OverlayView: class { setMap() {} getProjection() { return null; } },
    Point: class {},
    event: {addListener: () => ({remove() {}}), trigger() {}, clearInstanceListeners() {}},
    RenderingType: {VECTOR: 'VECTOR', RASTER: 'RASTER'}}};
const context = {
  addEventListener: page.addEventListener.bind(page),
  requestAnimationFrame: cb => setTimeout(cb, 1), cancelAnimationFrame: clearTimeout,
  performance: {now: () => Date.now()},
  MutationObserver: Watch, ResizeObserver: Watch,
  HTMLCanvasElement: class {}, Event, EventTarget, document: {body: {}}, console,
  location: {search: ''}, URLSearchParams,
  setTimeout, clearTimeout, setInterval, clearInterval,
};
vm.createContext(context);
vm.runInContext(fs.readFileSync(process.argv[2], 'utf8'), context);
const layer = context.riderMapCamera;
context.google = sdk;
page.dispatchEvent(new Event('movera-maps-ready'));

const out = {readyAtOnce: layer.ready()};
let next = 1;
const map = parts => {
  const div = element(`plugins.flutter.io/google_maps_${next}`);
  div.gm = parts?.gm ?? null;
  new context.google.maps.Map(div, {});
  return {id: next++, div};
};
const seen = parts => ({logo: parts.logo.set, text: parts.text.set});

(async () => {
  const plain = google();
  const first = map(plain);
  layer.legalUp(first.id, 217, 0);
  out.up = structuredClone(seen(plain));
  out.untouched = [plain.gm, plain.link, plain.img, plain.words]
    .every(part => Object.keys(part.set).length === 0);
  // Beside the promotion tab.
  layer.legalUp(first.id, 217, 62);
  out.beside = structuredClone(seen(plain).logo);
  // A sheet over the whole map: they stay inside it, 10 from its top.
  layer.legalUp(first.id, 900, 0);
  out.high = structuredClone(seen(plain));
  // The switch is off (or no sheet): back where Google put them.
  layer.legalUp(first.id, 0, 0);
  out.off = structuredClone(seen(plain));

  // 320 wide: the logo beside the tab would meet the text.
  const narrow = google(320, 259);
  layer.legalUp(map(narrow).id, 217, 62);
  out.narrow = structuredClone(seen(narrow));

  // Google's line grows after the logo was placed: the logo goes over it.
  const grows = google(390, 200);
  layer.legalUp(map(grows).id, 217, 62);
  out.short = grows.logo.set.translate;
  grows.text.offsetLeft = 131;
  watchers.findLast(w => w.on && w.target === grows.text).callback([]);
  out.grown = grows.logo.set.translate;

  // Google's page looks otherwise: nothing is moved, nothing breaks.
  const other = google();
  other.logo.style.position = 'static';
  layer.legalUp(map(other).id, 217, 0);
  out.other = structuredClone(seen(other));

  // The boxes come after the map: placed when they are there, then no more
  // watching.
  const late = google();
  const slow = map(null);
  layer.legalUp(slow.id, 217, 0);
  const watch = watchers.findLast(w => w.on && w.callback.toString().includes('legalWatch'));
  slow.div.gm = late.gm;
  watch?.callback([]);
  out.late = structuredClone(seen(late));
  out.watchEnds = watch?.on === false;

  layer.legalUp(99, 10, 0); // no such map
  layer.legalUp(first.id, 300, 0);
  first.div.isConnected = false;
  layer.release(first.id);
  await new Promise(resolve => setTimeout(resolve, 400));
  out.pooled = layer.stats().pooled;
  out.afterRelease = structuredClone(seen(plain)); // the next screen's own edge
  process.stdout.write(JSON.stringify(out));
  process.exit(0);
})();

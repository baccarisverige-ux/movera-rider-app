// Runs web/rider_map_camera.js against a fake Google map and prints, as
// JSON, where the page put Google's logo and legal text (the custom property
// the rule in index.html reads).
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
const element = id => {
  const properties = {};
  return {
    id, properties, isConnected: true,
    style: {
      setProperty(name, value) { properties[name] = value; },
      removeProperty(name) { delete properties[name]; },
    },
    addEventListener() {}, appendChild() {}, remove() {},
    querySelector: () => null, querySelectorAll: () => [], replaceChildren() {},
  };
};
// The script comes in late, as on the page: the layer waits for its signal.
const page = new EventTarget();
const google = {maps: {Map: FakeMap,
    OverlayView: class { setMap() {} getProjection() { return null; } },
    Point: class {},
    event: {addListener: () => ({remove() {}}), trigger() {}, clearInstanceListeners() {}},
    RenderingType: {VECTOR: 'VECTOR', RASTER: 'RASTER'}}};
const context = {
  addEventListener: page.addEventListener.bind(page),
  requestAnimationFrame: cb => setTimeout(cb, 1), cancelAnimationFrame: clearTimeout,
  performance: {now: () => Date.now()},
  MutationObserver: class { observe() {} disconnect() {} },
  HTMLCanvasElement: class {}, Event, EventTarget, document: {body: {}}, console,
  location: {search: ''}, URLSearchParams,
  setTimeout, clearTimeout, setInterval, clearInterval,
};
vm.createContext(context);
vm.runInContext(fs.readFileSync(process.argv[2], 'utf8'), context);
const layer = context.riderMapCamera;
context.google = google;
page.dispatchEvent(new Event('movera-maps-ready'));

(async () => {
  const up = div => div.properties['--movera-legal-up'] ?? null;
  const out = {readyAtOnce: layer.ready()};
  const div = element('plugins.flutter.io/google_maps_1');
  new context.google.maps.Map(div, {});
  out.before = up(div);
  layer.legalUp(1, 212.5);
  out.up = up(div);
  layer.legalUp(1, 0);
  out.down = up(div);
  layer.legalUp(1, -20);
  out.below = up(div);
  layer.legalUp(1, 300);
  layer.legalUp(99, 10); // no such map: nothing happens
  div.isConnected = false;
  layer.release(1);
  await new Promise(resolve => setTimeout(resolve, 400));
  out.pooled = layer.stats().pooled;
  out.afterRelease = up(div); // the next screen starts at its own edge
  process.stdout.write(JSON.stringify(out));
  process.exit(0);
})();

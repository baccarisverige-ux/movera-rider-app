// Runs web/rider_map_camera.js against a fake Google map and a fake page
// whose changes reach the layer's MutationObservers, and prints, as JSON,
// what happens to a reused map whose element Flutter puts in the page late.
//
// node rider_map_late_place_harness.js <rider_map_camera.js>
'use strict';
const fs = require('fs');
const vm = require('vm');

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const handlers = new WeakMap();
const on = (target, name) => {
  let byName = handlers.get(target);
  if (!byName) handlers.set(target, byName = {});
  return (byName[name] ||= []);
};
const event = {
  addListener(target, name, fn) { on(target, name).push(fn); return {remove() {}}; },
  trigger(target, name, ...args) { [...on(target, name)].forEach(fn => fn(...args)); },
  clearInstanceListeners(target) { handlers.delete(target); },
};
class FakeMap {
  constructor(div) { this.div = div; setTimeout(() => event.trigger(this, 'tilesloaded'), 5); }
  setOptions() {} setCenter() {} setZoom() {} setHeading() {} setTilt() {}
  getCenter() { return null; } getZoom() { return 3; } getHeading() { return 0; }
  getTilt() { return 0; } getRenderingType() { return 'VECTOR'; }
  moveCamera() {} panTo() {}
}
class OverlayView { setMap() {} getProjection() { return null; } }
const observers = new Set();
class MutationObserver {
  constructor(fn) { this.fn = fn; }
  observe() { observers.add(this); }
  disconnect() { observers.delete(this); }
}
const pageChanged = () => [...observers].forEach(o => o.fn([]));
const element = id => ({
  id, style: {}, isConnected: false, clientWidth: 390, clientHeight: 700, children: [],
  addEventListener() {}, removeEventListener() {},
  appendChild(child) { child.parent?.children.splice(child.parent.children.indexOf(child), 1);
    child.parent = this; this.children.push(child); },
  remove() { if (this.parent) this.parent.children.splice(this.parent.children.indexOf(this), 1);
    this.parent = null; },
  querySelector: () => null, querySelectorAll: () => [], replaceChildren() {},
});
const context = {
  google: {maps: {Map: FakeMap, OverlayView, Point: class {}, event,
    RenderingType: {VECTOR: 'VECTOR', RASTER: 'RASTER'}}},
  requestAnimationFrame: cb => setTimeout(() => cb(Date.now()), 16),
  cancelAnimationFrame: id => clearTimeout(id),
  performance: {now: () => Date.now()}, MutationObserver,
  HTMLCanvasElement: class {}, document: {body: {}}, console,
  location: {search: ''}, URLSearchParams,
  setTimeout, clearTimeout, setInterval, clearInterval,
  Math, Number, Promise, Map, Set, Proxy, Reflect,
};
vm.createContext(context);
vm.runInContext(fs.readFileSync(process.argv[2], 'utf8'), context);
const layer = context.riderMapCamera;

const mount = id => {
  const div = element(`plugins.flutter.io/google_maps_${id}`);
  return {id, div, map: new context.google.maps.Map(div)};
};
const show = screen => { screen.div.isConnected = true; pageChanged(); };
const hide = screen => { screen.div.isConnected = false; pageChanged(); };
// The map's own box stands in this screen's element.
const has = (screen, box) => screen.div.children.includes(box);

(async () => {
  const out = {};
  const first = mount(1);
  const box = first.div; // the first element stays the map's own box
  show(first);
  hide(first);
  await sleep(300);
  out.pooledAfterFirst = layer.stats().pooled;

  // Home comes back: its map is there, its place comes with a slow frame.
  const home = mount(2);
  let news = 0;
  event.addListener(home.map, 'idle', () => { news += 1; });
  pageChanged();
  await sleep(400);
  pageChanged();
  show(home);
  await sleep(300);
  event.trigger(home.map, 'idle');
  out.late = {hasMap: has(home, box), known: layer.has(2), pooled: layer.stats().pooled,
    news, sameMap: home.map === first.map};

  // Once it was seen, leaving gives the map back as before.
  hide(home);
  await sleep(300);
  out.left = {known: layer.has(2), pooled: layer.stats().pooled};

  // A screen gone within one frame was never seen: the next screen that
  // needs a map gets that one, no new one is made.
  const gone = mount(3);
  pageChanged();
  await sleep(300);
  const next = mount(4);
  show(next);
  out.gone = {known: layer.has(3), nextHasMap: has(next, box), created: layer.stats().created,
    sameMap: gone.map === next.map};

  // The app says itself that a screen never seen is closed.
  hide(next);
  await sleep(300);
  mount(5);
  pageChanged();
  layer.release(5);
  await sleep(300);
  out.closed = {known: layer.has(5), pooled: layer.stats().pooled};
  process.stdout.write(JSON.stringify(out));
  process.exit(0);
})();

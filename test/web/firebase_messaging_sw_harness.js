// Runs a service worker file in a fake worker scope with one window
// client, delivers one push and prints, as JSON, what the tab received
// (postMessage) and what the system tray showed (showNotification).
//
// node firebase_messaging_sw_harness.js <worker.js> <visible|hidden|none|driver-visible> <payload json> [click]
//
// A JSON list of payloads is delivered one after the other; `tray` is what
// the system then still shows (a new notice replaces the one with its tag).
//
// With `click` the first shown notification is then tapped; `none` has no
// open tab (contract v0.18.3, R7). `driver-visible` has a hidden rider tab
// and a visible driver app tab on the same origin (both apps are served
// from one github.io origin, finding D7).
'use strict';
const fs = require('fs');
const vm = require('vm');

const [workerPath, visibility, payload, action] = process.argv.slice(2);
const focused = [];
const opened = [];
const listeners = {};
const posted = [];
const shown = [];
const driverPosted = [];
const client = {
  url: 'https://apps.test/movera-rider-app/',
  visibilityState: visibility === 'driver-visible' ? 'hidden' : visibility,
  postMessage: (message) => posted.push(message),
  focus: async () => { focused.push(client.url); },
};
const driver = {
  url: 'https://apps.test/Movera-driver-app/',
  visibilityState: 'visible',
  postMessage: (message) => driverPosted.push(message),
  focus: async () => { focused.push(driver.url); },
};
const windows = visibility === 'none' ? [] : visibility === 'driver-visible' ? [driver, client] : [client];
const self = {
  addEventListener: (type, listener) => { listeners[type] = listener; },
  skipWaiting: () => {},
  clients: {
    matchAll: async () => windows,
    claim: async () => {},
    openWindow: async (url) => { opened.push(url); },
  },
  registration: {
    scope: 'https://apps.test/movera-rider-app/',
    showNotification: async (title, options) => { shown.push({title, ...options}); },
  },
};
vm.runInNewContext(fs.readFileSync(workerPath, 'utf8'), {self, URL});

const deliver = (json) => {
  let done = Promise.resolve();
  listeners.push({
    data: json === null ? null : {json},
    waitUntil: (promise) => { done = promise; },
  });
  return done;
};
let list = null;
try { list = JSON.parse(payload); } catch (_) { /* a broken push */ }
const pending = Array.isArray(list)
  ? list.reduce((before, one) => before.then(() => deliver(() => one)), Promise.resolve())
  : deliver(payload === 'NO_DATA' ? null : () => JSON.parse(payload));
const tray = () => shown.filter((one, i) =>
  !one.tag || !shown.slice(i + 1).some((later) => later.tag === one.tag));
pending
  .then(() => {
    if (action !== 'click' || shown.length === 0) return undefined;
    let tapped = Promise.resolve();
    listeners.notificationclick({
      notification: {data: shown[0].data, close: () => {}},
      waitUntil: (promise) => { tapped = promise; },
    });
    return tapped;
  })
  .then(() => process.stdout.write(JSON.stringify({posted, driverPosted, shown, tray: tray(), focused, opened})));

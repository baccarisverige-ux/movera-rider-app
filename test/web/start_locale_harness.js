// Runs index.html's language check (when the page has one) in front of a
// model of the browser's navigator, and prints, as JSON, the languages
// Flutter's engine then reads and the first of them it cannot read.
//
// The engine makes `new Intl.Locale(code)` of every navigator.languages
// entry before the app starts (platform_dispatcher.dart,
// parseBrowserLanguages); one code it cannot read ends the start.
//
// node start_locale_harness.js <index.html> <languages JSON> [<languages JSON after a change>]
'use strict';
const fs = require('fs');
const vm = require('vm');

const html = fs.readFileSync(process.argv[2], 'utf8');
let languages = JSON.parse(process.argv[3]);

class Navigator {
  get languages() { return languages; }
}
const navigator = new Navigator();
const listeners = [];
const sandbox = {
  navigator,
  addEventListener: (name, call) => {
    if (name === 'languagechange') listeners.push(call);
  },
};
sandbox.window = sandbox;
vm.createContext(sandbox);

const from = html.indexOf('<script id="movera-start-locale">');
const engine = html.indexOf('src="flutter_bootstrap.js"');
if (from >= 0) {
  const start = html.indexOf('>', from) + 1;
  vm.runInContext(html.slice(start, html.indexOf('</script>', start)), sandbox);
}
if (process.argv[4]) {
  languages = JSON.parse(process.argv[4]);
  listeners.forEach((call) => call());
}

const read = navigator.languages;
let unreadable = null;
for (const code of read || []) {
  try { new Intl.Locale(code); } catch (_) { unreadable = code; break; }
}
process.stdout.write(JSON.stringify({
  read,
  unreadable,
  untouched: read === languages &&
    !Object.prototype.hasOwnProperty.call(navigator, 'languages'),
  beforeEngine: from >= 0 && from < engine,
}));

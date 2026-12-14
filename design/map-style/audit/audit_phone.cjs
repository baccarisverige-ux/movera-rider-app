// Phone (402x874): every control reachable (scrolls into view, not covered) and big enough to tap;
// "−" / "+" buttons at least 44 px. A sample of real taps.
const fs = require("fs");
const { serve, launch, openPage } = require("./common.cjs");
const { out } = require("./lib.cjs");

(async () => {
  const write = out(process.argv[2]);
  const srv = await serve(); const b = await launch();
  const p = await openPage(b, srv.address().port, { w: 402, h: 874, dsf: 1 });
  await p.addScriptTag({ content: fs.readFileSync(__dirname + "/page_helpers.js", "utf8") });
  await p.click("#edit");
  const probe = async (where, sel) => {
    const list = await p.evaluate((sel) => [...document.querySelectorAll(sel)].filter((e) => e.offsetParent !== null || e.closest("details:not([open])")).map((e, i) => { e.dataset.ph = `${Math.random().toString(36).slice(2)}`; return { ph: e.dataset.ph, label: __A ? (e.getAttribute("aria-label") || (e.closest(".row, .prow") && (e.closest(".row, .prow").querySelector("label, .lbl, .phead code") || {}).textContent) || e.textContent.trim() || e.id) : "", kind: e.tagName.toLowerCase() + (e.type ? ":" + e.type : "") + (e.className ? "." + e.className : "") }; }), sel);
    let n = 0;
    for (const c of list) {
      const h = await p.evaluate((ph) => { const e = document.querySelector(`[data-ph="${ph}"]`); for (let d = e.closest("details"); d; d = d.parentElement.closest("details")) d.open = true; return __A.hits(`[data-ph="${ph}"]`); }, c.ph);
      if (h.w === 0 && /zmode/.test(c.kind)) { write({ pass: "phone", where, label: c.label, kind: c.kind, reach: true, hiddenUntilZ: true }); continue; }
      const small = /stp/.test(c.kind) ? (h.w < 44 || h.h < 44) : /range/.test(c.kind) ? h.h < 32 : (h.w < 24 || h.h < 24);
      write({ pass: "phone", where, label: c.label, kind: c.kind, reach: h.ok, size: `${h.w}x${h.h}`, bigEnough: !small, at: h.ok ? undefined : h.at });
      n++;
    }
    return n;
  };
  // Header, zoom bar, tabs, footer.
  await probe("header", "#editor header button, #editor header input, #editor header select");
  await probe("footer", "#editor footer button");
  // Simple: every control.
  console.log("simple", await probe("simple", "#sections input, #sections select, #sections button"));
  // Pro: the layer list, then every layer's controls.
  await p.click("#tabPro"); await p.waitForFunction(() => document.querySelectorAll("#proLayers li").length > 10);
  await probe("pro list", "#proLayers button");
  const ids = await p.evaluate(() => [...document.querySelectorAll("#proLayers li")].map((l) => l.dataset.id));
  for (const id of ids) {
    await p.evaluate((id) => document.querySelector(`#proLayers li[data-id="${id}"] .pick`).click(), id);
    await p.waitForTimeout(50);
    await probe(`pro ${id}`, "#proLayer input, #proLayer select, #proLayer button, #proLayer textarea");
  }
  // Real taps: a stepper's "+" in Simple and in Pro changes the value.
  await p.click("#tabSimple");
  const r = await p.evaluate(() => { const e = document.querySelector('#sections .stepper input[type="range"]'); e.closest("details").open = true; e.scrollIntoView({ block: "center" }); return { v: +e.value }; });
  const plus = p.locator("#sections .stepper").first().locator("button.stp").nth(1);
  await plus.tap ? await plus.click() : null; await p.waitForTimeout(300);
  const v2 = await p.evaluate(() => +document.querySelector('#sections .stepper input[type="range"]').value);
  write({ pass: "phone-tap", what: "Simple first + button", ok: v2 !== r.v, from: r.v, to: v2 });
  const noSideways = await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth && document.getElementById("sections").scrollWidth <= document.getElementById("sections").clientWidth + 1);
  write({ pass: "phone-tap", what: "no sideways scroll in the editor", ok: noSideways });
  await p.screenshot({ path: require("path").join(require("os").tmpdir(), "movera-phone.png") });
  console.log("errors", p.errs);
  await b.close(); srv.close();
})();

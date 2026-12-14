// Pro tab audit: every property of every layer. Set, expected value, undo/redo, pixels, reset,
// Z (per zoom), per-zoom mode, −/+ steppers.
// Usage: node audit_pro.cjs <out.jsonl> <fromLayer> <toLayer>
const fs = require("fs");
const { serve, launch, openPage, idle, HERE } = require("./common.cjs");
const { makeAudit, out } = require("./lib.cjs");
const W = 1100, H = 760;
const CLIP = { x: 0, y: 115, width: 700, height: 630 };
const SPEC = JSON.parse(fs.readFileSync(HERE + "/spec/maplibre-style-spec-24.8.1.json", "utf8"));

// A value of the right type for a text / JSON property.
function sample(def, prop, image) {
  if (def.type === "array") {
    if (def.value === "number") return prop.endsWith("dasharray") ? [2, 2] : Array(def.length || 2).fill(prop.includes("translate") ? 8 : 1.5);
    if (def.value === "enum") return Object.keys(def.values).slice(0, 2);
    if (def.value === "string") return ["TEST"];
  }
  if (def.type === "padding") return [6];
  if (def.type === "formatted" || def.type === "string") return "TEST";
  if (def.type === "resolvedImage") return image;
  if (def.type === "variableAnchorOffsetCollection") return ["top", [0, 1], "bottom", [0, -1]];
  if (def.type === "numberArray") return [2];
  if (def.type === "colorArray") return ["#FF00FF"];
  return null;
}

(async () => {
  const file = process.argv[2], L0 = +(process.argv[3] || 0), L1 = +(process.argv[4] || 1e9);
  // ONLY_FILE: a file with "layer:prop" lines; just those rows.
  const onlyP = process.env.ONLY_FILE ? new Set(fs.readFileSync(process.env.ONLY_FILE, "utf8").split("\n").filter(Boolean)) : null;
  // ONLY_LAYERS: a regular expression on layer ids (every property of those layers).
  const onlyRe = process.env.ONLY_LAYERS ? new RegExp(process.env.ONLY_LAYERS) : null;
  const keep = (L, r) => (!onlyP || onlyP.has(`${L.id}:${r.prop}`)) && (!onlyRe || onlyRe.test(L.id));
  const anyIn = (L) => (!onlyP || [...onlyP].some((k) => k.startsWith(L.id + ":"))) && (!onlyRe || onlyRe.test(L.id));
  const write = out(file);
  const srv = await serve(); const b = await launch();
  const p = await openPage(b, srv.address().port, { w: W, h: H });
  await p.addScriptTag({ content: fs.readFileSync(__dirname + "/page_helpers.js", "utf8") });
  await p.evaluate(() => { map.setMaxZoom(19); });
  await p.click("#edit"); await p.click("#tabPro");
  await p.waitForFunction(() => document.querySelectorAll("#proLayers li").length > 10, null, { timeout: 60000 });
  const A = makeAudit(p, CLIP);
  await idle(p);
  const image = await p.evaluate(() => map.listImages().find((n) => !n.startsWith("inspect")) || "");
  const layers = await p.evaluate(() => map.getStyle().layers.filter((l) => !l.id.startsWith("inspect-")).map((l) => ({ id: l.id, type: l.type })));
  const t0 = Date.now();
  // Turn on a layer that starts hidden (through the Simple settings), so its edits can be seen.
  const show = async (id, on) => {
    const hidden = await p.evaluate((id) => map.getLayoutProperty(id, "visibility") === "none", id);
    if (on && !hidden) return false;
    await p.evaluate(([id, on]) => {
      const s = __movera.settings, g = s.g;
      if (id === "building_3d") g.b3d = on;
      else if (id === "building_landmark") { g.b3d = on; g.lm = on; }
      else if (id === "hillshade") g.hs = on;
      else { s.L[id] = s.L[id] || {}; if (on) s.L[id].v = true; else delete s.L[id].v; }
      __movera.changed();
    }, [id, on]);
    await p.waitForTimeout(450);
    return true;
  };
  const selectLayer = (id) => p.evaluate((id) => { document.querySelector(`#proLayers li[data-id="${id}"] .pick`).click(); }, id);
  const rowsAll = () => p.evaluate(() => [...document.querySelectorAll("#proLayer .prow")].map((r, j) => {
    const d = r.closest("details"); const sum = d && d.querySelector(":scope > summary").textContent;
    const c = r.querySelector(".pctl");
    const kind = /^Paint/.test(sum) ? "paint" : "layout";
    const ctl = c.querySelector('input[type="color"]') ? "color" : c.querySelector('input[type="range"]') ? "number"
      : c.querySelector("select:not(.zmode)") ? "select" : c.querySelector('input[type="checkbox"]') ? "boolean" : c.querySelector("input.pjson") ? "json" : "other";
    return { j, prop: r.querySelector(".phead code").textContent, kind, ctl, z: !!r.querySelector(".zbtn"),
      need: (r.querySelector(".pneed") || {}).textContent || "" };
  }));
  // Set row j to a clearly different value; returns the value the property should now have.
  let curL = null;
  const rows = async () => (await rowsAll()).filter((r) => keep(curL, r));
  const setRow = (j, sampleVal) => p.evaluate(([j, sampleVal]) => {
    const r = document.querySelectorAll("#proLayer .prow")[j]; const c = r.querySelector(".pctl");
    const fire = (e, ...t) => t.forEach((x) => e.dispatchEvent(new Event(x, { bubbles: true })));
    let e;
    if ((e = c.querySelector('input[type="color"]'))) { const to = e.value.toUpperCase() === "#FF00FF" ? "#00C8FF" : "#FF00FF"; e.value = to; fire(e, "input"); return { to, expect: to }; }
    if ((e = c.querySelector('input[type="range"]'))) {
      const min = +e.min, max = +e.max, v = +e.value;
      e.value = v > (min + max) / 2 ? min + (max - min) * 0.15 : max - (max - min) * 0.15;
      if (+e.value === v) e.value = v === max ? min : max;
      fire(e, "input"); return { from: v, to: +e.value, expect: +e.value };
    }
    if ((e = c.querySelector("select:not(.zmode)"))) {
      const opts = [...e.options].map((o) => o.value); const v = e.value;
      const to = opts[(opts.indexOf(v) + 1) % opts.length]; e.value = to; fire(e, "change");
      const isFont = r.querySelector(".phead code").textContent === "text-font";
      return { from: v, to, expect: isFont ? [to] : to };
    }
    if ((e = c.querySelector('input[type="checkbox"]'))) { e.checked = !e.checked; fire(e, "change"); return { to: e.checked, expect: e.checked }; }
    if ((e = c.querySelector("input.pjson"))) {
      if (sampleVal === null) return { skip: true };
      e.value = typeof sampleVal === "string" ? sampleVal : JSON.stringify(sampleVal); fire(e, "change"); return { to: sampleVal, expect: sampleVal };
    }
    return { skip: true };
  }, [j, sampleVal]);
  const actual = (id, kind, prop) => p.evaluate(([id, kind, prop]) => kind === "paint" ? map.getPaintProperty(id, prop) : map.getLayoutProperty(id, prop), [id, kind, prop]);
  const eq = (a, b2) => {
    if (typeof a === "number" && typeof b2 === "number") return Math.abs(a - b2) < 2e-3 * Math.max(1, Math.abs(a));
    if (typeof a === "string" && typeof b2 === "string") {
      // Colours by value ("#00000000" is "rgba(0, 0, 0, 0)").
      const c = (t) => { const m = t.trim().toLowerCase().match(/^#([0-9a-f]{6})([0-9a-f]{2})?$/); if (m) return [0, 2, 4].map((i) => parseInt(m[1].slice(i, i + 2), 16)).concat(+(parseInt(m[2] || "ff", 16) / 255).toFixed(2)).join(",");
        const r = t.match(/^rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)$/); return r ? [r[1], r[2], r[3]].map((n) => Math.round(+n)).concat(+(+(r[4] ?? 1)).toFixed(2)).join(",") : t.toLowerCase(); };
      return c(a) === c(b2);
    }
    return JSON.stringify(a) === JSON.stringify(b2);
  };

  for (let li = L0; li < Math.min(L1, layers.length); li++) {
    const L = layers[li]; curL = L;
    if (!anyIn(L)) continue;
    const shown = await show(L.id, true);
    await selectLayer(L.id); await p.waitForTimeout(80);
    const rs = await rows();
    console.log(`layer ${li} ${L.id} ${rs.length} props ${Math.round((Date.now() - t0) / 1000)}s`);
    for (const r of rs) {
      const def = (SPEC[`${r.kind}_${L.type}`] || {})[r.prop] || {};
      const rec = { pass: "set", layer: L.id, type: L.type, prop: r.prop, kind: r.kind, ctl: r.ctl, need: r.need || undefined };
      try {
        const base = await A.snap(); const e0 = p.errs.length;
        const s = await setRow(r.j, sample(def, r.prop, image));
        if (s.skip) { rec.note = "no sample value for this type"; write(rec); continue; }
        rec.to = s.to;
        await p.waitForTimeout(420);
        const got = await actual(L.id, r.kind, r.prop);
        rec.setOK = eq(got, s.expect); if (!rec.setOK) rec.got = got;
        const after = await A.snap();
        const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
        rec.nChanged = d.props.length; rec.changed = d.props.slice(0, 6);
        if (d.props.length) Object.assign(rec, await A.check(base, after, d));
        if (d.props.length && !rec.pixels && !r.need) {   // a second look at every view with features
          await A.click("redo"); await p.waitForTimeout(40);
          const r2 = await A.checkEverywhere(base, after, d);
          rec.pixels = r2.pixels; rec.view = r2.view; rec.tried = r2.tried; rec.back = rec.back && r2.back;
        }
        // Redo, then reset with ↺: back to the style's value.
        if (d.props.length) {
          await A.click("redo"); await p.waitForTimeout(30);
          await p.evaluate((j) => document.querySelectorAll("#proLayer .prow")[j].querySelector(".mini").click(), r.j);
          await p.waitForTimeout(420);
          rec.resetOK = A.sameNC(await A.snap(), base);
        }
        rec.errors = p.errs.slice(e0);
        if (!A.sameNC(await A.snap(), base)) { rec.drift = true; }
      } catch (e) { rec.fail = String(e).slice(0, 200); }
      write(rec);
    }
    if (shown) await show(L.id, false);
  }

  // Z, per-zoom mode and steppers at Stockholm z14.
  await A.jump(0);
  for (let li = L0; li < Math.min(L1, layers.length); li++) {
    const L = layers[li]; curL = L;
    if (!anyIn(L)) continue;
    const shownZ = await show(L.id, true);
    await selectLayer(L.id); await p.waitForTimeout(80);
    const rs = await rows();
    await p.evaluate(() => map.jumpTo({ zoom: 14 }));
    for (const r of rs.filter((x) => x.z)) {
      const rec = { pass: "z", layer: L.id, prop: r.prop, kind: r.kind };
      try {
        // Z is switched off where the value depends on the data (an expression): not applicable.
        if (await p.evaluate((j) => document.querySelectorAll("#proLayer .prow")[j].querySelector(".zbtn").disabled, r.j)) { rec.na = "Z is off here: the value depends on the data"; rec.zOK = true; rec.undoOK = true; write(rec); continue; }
        const base = await A.snap(); const e0 = p.errs.length;
        await p.evaluate((j) => document.querySelectorAll("#proLayer .prow")[j].querySelector(".zbtn").click(), r.j);
        await p.waitForTimeout(420);
        await p.evaluate(() => map.jumpTo({ zoom: 16 })); await p.waitForTimeout(80);
        await setRow(r.j, null); await p.waitForTimeout(420);
        const now = await actual(L.id, r.kind, r.prop);
        const old = await p.evaluate(([b2, id, pr]) => { const w = JSON.parse(b2["L:" + id]); return w.p[pr] ?? w.y[pr] ?? (pr === "fill-outline-color" ? w.p["fill-color"] : undefined); }, [base, L.id, r.prop]);
        const def = (SPEC[`${r.kind}_${L.type}`] || {})[r.prop] || {};
        const v = await p.evaluate(([now, old, dflt]) => ({ n14: __A.valueAtZoom(now, 14), o14: __A.valueAtZoom(old ?? dflt, 14), n16: __A.valueAtZoom(now, 16), o16: __A.valueAtZoom(old ?? dflt, 16), s: JSON.stringify(now) }), [now, old, def.default]);
        rec.zoomExpr = v.s.includes('["zoom"]'); rec.same14 = eq(v.n14, v.o14); rec.diff16 = !eq(v.n16, v.o16);
        rec.zOK = rec.zoomExpr && rec.same14 && rec.diff16; if (!rec.zOK) rec.v = v;
        await A.click("undo"); await p.waitForTimeout(40); await A.click("undo"); await p.waitForTimeout(40);
        await p.evaluate(() => map.jumpTo({ zoom: 14 })); await p.waitForTimeout(80);
        rec.undoOK = A.sameNC(await A.snap(), base);
        rec.errors = p.errs.slice(e0);
      } catch (e) { rec.fail = String(e).slice(0, 200); await p.evaluate(() => map.jumpTo({ zoom: 14 })); }
      write(rec);
    }
    // Per-zoom mode
    await p.evaluate(() => __movera.setZoomMode(true));
    for (const r of rs) {
      const def = (SPEC[`${r.kind}_${L.type}`] || {})[r.prop] || {};
      const rec = { pass: "zoommode", layer: L.id, prop: r.prop, kind: r.kind, zoomable: r.z };
      try {
        const base = await A.snap(); const e0 = p.errs.length;
        const dataOnlyPre = r.z && await p.evaluate((j) => { const z = document.querySelectorAll("#proLayer .prow")[j].querySelector(".zbtn"); return !!(z && z.disabled); }, r.j);
        await p.evaluate(() => { document.getElementById("status").textContent = ""; });
        const s = await setRow(r.j, sample(def, r.prop, image));
        if (s.skip) { rec.note = "skipped"; write(rec); continue; }
        await p.waitForTimeout(420);
        const now = await actual(L.id, r.kind, r.prop);
        const dataOnly = dataOnlyPre;
        if (dataOnly) {   // depends on the data: changes everywhere and says so
          rec.note = await p.evaluate(() => document.getElementById("status").textContent);
          rec.zmOK = /can't change per zoom/.test(rec.note);
        } else if (r.z) {
          const old = await p.evaluate(([b2, id, pr]) => { const w = JSON.parse(b2["L:" + id]); return w.p[pr] ?? w.y[pr] ?? (pr === "fill-outline-color" ? w.p["fill-color"] : undefined); }, [base, L.id, r.prop]);
          const v = await p.evaluate(([now, old, dflt]) => ({ n14: __A.valueAtZoom(now, 14), o14: __A.valueAtZoom(old ?? dflt, 14), n12: __A.valueAtZoom(now, 12), o12: __A.valueAtZoom(old ?? dflt, 12), n16: __A.valueAtZoom(now, 16), o16: __A.valueAtZoom(old ?? dflt, 16) }), [now, old, def.default]);
          rec.zmOK = !eq(v.n14, v.o14) && eq(v.n12, v.o12) && eq(v.n16, v.o16); if (!rec.zmOK) rec.v = v;
        } else {
          rec.note = await p.evaluate(() => document.getElementById("status").textContent);
          rec.zmOK = eq(now, s.expect) && /can't change per zoom/.test(rec.note);
          if (!rec.zmOK) rec.got = now;
        }
        await A.click("undo"); await p.waitForTimeout(40);
        rec.undoOK = A.sameNC(await A.snap(), base);
        rec.errors = p.errs.slice(e0);
      } catch (e) { rec.fail = String(e).slice(0, 200); }
      write(rec);
    }
    await p.evaluate(() => __movera.setZoomMode(false));
    // Steppers: a real click on + (or − at the top).
    for (const r of rs.filter((x) => x.ctl === "number")) {
      const rec = { pass: "stepper", layer: L.id, prop: r.prop };
      try {
        const base = await A.snap(); const e0 = p.errs.length;
        const info = await p.evaluate((j) => { const e = document.querySelectorAll("#proLayer .prow")[j].querySelector('input[type="range"]'); return { v: +e.value, max: +e.max, step: +e.step }; }, r.j);
        await p.evaluate(() => document.querySelectorAll("#proLayer details").forEach((d) => (d.open = true)));
        const btn = p.locator("#proLayer .prow").nth(r.j).locator("button.stp").nth(info.v >= info.max ? 0 : 1);
        await btn.click(); await p.waitForTimeout(420);
        const v2 = await p.evaluate((j) => +document.querySelectorAll("#proLayer .prow")[j].querySelector('input[type="range"]').value, r.j);
        const got = await actual(L.id, r.kind, r.prop);
        rec.step = +(v2 - info.v).toFixed(4); rec.fine = info.step;
        rec.stepOK = rec.step !== 0 && eq(got, v2); if (!rec.stepOK) rec.got = got;
        await A.click("undo"); await p.waitForTimeout(40);
        rec.undoOK = A.sameNC(await A.snap(), base);
        rec.errors = p.errs.slice(e0);
      } catch (e) { rec.fail = String(e).slice(0, 200); }
      write(rec);
    }
    if (shownZ) await show(L.id, false);
  }
  console.log("done", Math.round((Date.now() - t0) / 1000), "s errors", p.errs.length);
  await b.close(); srv.close();
})();

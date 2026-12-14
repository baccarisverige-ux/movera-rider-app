// Second look at every control that changed the style but showed no pixel change:
// try every test view where its layer has features (most features first).
// Also re-runs the full set check for given Simple indices (after a fix): RERUN=12,30 node audit_retry.cjs …
// Usage: node audit_retry.cjs <out.jsonl> <in.jsonl>...
const fs = require("fs");
const { serve, launch, openPage, idle, HERE } = require("./common.cjs");
const { makeAudit, out } = require("./lib.cjs");
const W = 1100, H = 760;
const CLIP = { x: 0, y: 115, width: 700, height: 630 };
const SPEC = JSON.parse(fs.readFileSync(HERE + "/spec/maplibre-style-spec-24.8.1.json", "utf8"));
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
  return null;
}

(async () => {
  const [file, ...ins] = process.argv.slice(2);
  const rerun = new Set((process.env.RERUN || "").split(",").filter(Boolean).map(Number));
  const recs = ins.flatMap((f) => fs.readFileSync(f, "utf8").trim().split("\n").map((l) => JSON.parse(l)));
  const todoS = recs.filter((r) => r.pass === "set" && r.i !== undefined && ((r.nChanged && r.pixels === 0) || rerun.has(r.i)));
  const todoP = recs.filter((r) => r.pass === "set" && r.layer && r.nChanged && r.pixels === 0 && !r.need);
  console.log("simple", todoS.length, "pro", todoP.length);
  const write = out(file);
  const srv = await serve(); const b = await launch();
  const p = await openPage(b, srv.address().port, { w: W, h: H });
  await p.addScriptTag({ content: fs.readFileSync(__dirname + "/page_helpers.js", "utf8") });
  await p.evaluate(() => map.setMaxZoom(19));
  await p.click("#edit");
  const A = makeAudit(p, CLIP);
  await idle(p);
  await p.evaluate(() => __A.simpleControls());
  for (const r of todoS) {
    const rec = { pass: "retry", i: r.i, label: r.label };
    try {
      const base = await A.snap(); const e0 = p.errs.length;
      const s = await p.evaluate((q) => __A.setDifferent(q), `[data-a="${r.i}"]`);
      await p.waitForTimeout(450);
      const after = await A.snap();
      const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
      rec.nChanged = d.props.length; rec.changed = d.props.slice(0, 6);
      if (rerun.has(r.i)) {
        // Full check again (after a fix): undo / redo / back plus pixels.
        Object.assign(rec, await A.check(base, after, d)); rec.full = true;
        if (!rec.pixels) { await A.click("redo"); await p.waitForTimeout(40); Object.assign(rec, await A.checkEverywhere(base, after, d), { undo: rec.undo, redo: rec.redo }); }
      } else if (d.props.length) Object.assign(rec, await A.checkEverywhere(base, after, d));
      rec.errors = p.errs.slice(e0);
    } catch (e) { rec.fail = String(e).slice(0, 200); }
    write(rec); console.log("S", r.i, r.label, rec.pixels, rec.view);
  }
  if (todoP.length) {
    await p.click("#tabPro"); await p.waitForFunction(() => document.querySelectorAll("#proLayers li").length > 10);
    const image = await p.evaluate(() => map.listImages().find((n) => !n.startsWith("inspect")) || "");
    for (const r of todoP) {
      const rec = { pass: "retry", layer: r.layer, prop: r.prop };
      try {
        rec.shownForTest = await p.evaluate((id) => {
          if (map.getLayoutProperty(id, "visibility") !== "none") return false;
          const s = __movera.settings, g = s.g;
          if (id === "building_3d") g.b3d = true; else if (id === "building_landmark") { g.b3d = true; g.lm = true; } else if (id === "hillshade") g.hs = true;
          else { s.L[id] = s.L[id] || {}; s.L[id].v = true; }
          __movera.changed(); return true;
        }, r.layer);
        if (rec.shownForTest) await p.waitForTimeout(450);
        await p.evaluate((id) => document.querySelector(`#proLayers li[data-id="${id}"] .pick`).click(), r.layer);
        await p.waitForTimeout(80);
        const base = await A.snap(); const e0 = p.errs.length;
        const type = await p.evaluate((id) => map.getLayer(id).type, r.layer);
        const def = (SPEC[`${r.kind}_${type}`] || {})[r.prop] || {};
        await p.evaluate(([prop, sampleVal]) => {
          const row = [...document.querySelectorAll("#proLayer .prow")].find((x) => x.querySelector(".phead code").textContent === prop);
          const c = row.querySelector(".pctl"); const fire = (e, ...t) => t.forEach((x) => e.dispatchEvent(new Event(x, { bubbles: true })));
          let e;
          if ((e = c.querySelector('input[type="color"]'))) { e.value = e.value.toUpperCase() === "#FF00FF" ? "#00C8FF" : "#FF00FF"; fire(e, "input"); return; }
          if ((e = c.querySelector('input[type="range"]'))) { const min = +e.min, max = +e.max, v = +e.value; e.value = v > (min + max) / 2 ? min + (max - min) * 0.15 : max - (max - min) * 0.15; fire(e, "input"); return; }
          if ((e = c.querySelector("select:not(.zmode)"))) { const o = [...e.options].map((x) => x.value); e.value = o[(o.indexOf(e.value) + 1) % o.length]; fire(e, "change"); return; }
          if ((e = c.querySelector('input[type="checkbox"]'))) { e.checked = !e.checked; fire(e, "change"); return; }
          if ((e = c.querySelector("input.pjson"))) { e.value = typeof sampleVal === "string" ? sampleVal : JSON.stringify(sampleVal); fire(e, "change"); }
        }, [r.prop, sample(def, r.prop, image)]);
        await p.waitForTimeout(450);
        const after = await A.snap();
        const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
        rec.nChanged = d.props.length;
        if (d.props.length) Object.assign(rec, await A.checkEverywhere(base, after, d));
        // Leave the property as it was (↺).
        await p.evaluate((prop) => { const row = [...document.querySelectorAll("#proLayer .prow")].find((x) => x.querySelector(".phead code").textContent === prop); row.querySelector(".mini").click(); }, r.prop);
        await p.waitForTimeout(450);
        if (rec.shownForTest) {
          await p.evaluate((id) => { const s = __movera.settings, g = s.g;
            if (id === "building_3d") g.b3d = false; else if (id === "building_landmark") { g.b3d = false; g.lm = false; } else if (id === "hillshade") g.hs = false;
            else delete s.L[id].v; __movera.changed(); }, r.layer);
          await p.waitForTimeout(450);
        }
        rec.errors = p.errs.slice(e0);
      } catch (e) { rec.fail = String(e).slice(0, 200); }
      write(rec); console.log("P", r.layer, r.prop, rec.pixels, rec.view);
    }
  }
  await b.close(); srv.close();
})();

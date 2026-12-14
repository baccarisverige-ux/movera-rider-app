// Simple tab audit: every control, its Z (per zoom), per-zoom mode, and the −/+ steppers.
// Usage: node audit_simple.cjs <out.jsonl> [from] [to]
const fs = require("fs");
const { serve, launch, openPage, idle } = require("./common.cjs");
const { makeAudit, out } = require("./lib.cjs");
const W = 1100, H = 760;
const CLIP = { x: 0, y: 115, width: 700, height: 630 };

(async () => {
  const file = process.argv[2], from = +(process.argv[3] || 0), to = +(process.argv[4] || 1e9);
  // ONLY=1,2,3: just these controls. ENHANCED=1: with the layers that start hidden turned on
  // (3D buildings and landmarks, hillshade, water outline, coastline glow).
  const only = process.env.ONLY ? new Set(process.env.ONLY.split(",").map(Number)) : null;
  // ONLY_LABELS_FILE: "path | label" lines (stable across editor changes, unlike the index).
  const onlyL = process.env.ONLY_LABELS_FILE ? new Set(require("fs").readFileSync(process.env.ONLY_LABELS_FILE, "utf8").split("\n").filter(Boolean)) : null;
  const pick = (c) => c.i >= from && c.i < to && (!only || only.has(c.i)) && (!onlyL || onlyL.has(`${c.path} | ${c.label}`));
  const write = out(file);
  const srv = await serve(); const b = await launch();
  const p = await openPage(b, srv.address().port, { w: W, h: H });
  await p.addScriptTag({ content: fs.readFileSync(__dirname + "/page_helpers.js", "utf8") });
  await p.evaluate(() => { map.setMaxZoom(19); });
  await p.click("#edit");
  if (process.env.ENHANCED) {
    await p.evaluate(() => { const s = __movera.settings; Object.assign(s.g, { b3d: true, lm: true, hs: true, terrain: true, bhc: true });
      for (const id of ["water_outline", "water_glow"]) { s.L[id] = s.L[id] || {}; s.L[id].v = true; } __movera.changed(); __movera.syncAll(); });
    await p.waitForTimeout(500);
  }
  const A = makeAudit(p, CLIP);
  await idle(p);
  const controls = await p.evaluate(() => __A.simpleControls());
  const errsAt = () => p.errs.length;
  const sel = (i) => `[data-a="${i}"]`;
  const retag = () => p.evaluate(() => __A.simpleControls().length);
  const t0 = Date.now();

  // 1. Every control: set a clearly different value, check style, undo/redo, pixels.
  for (const c of controls) {
    if (!pick(c)) continue;
    const rec = { pass: "set", i: c.i, path: c.path, label: c.label, kind: c.type || c.tag };
    if (c.tag === "button") { rec.note = "action button (fly-through): checked separately"; write(rec); continue; }
    try {
      await A.jump(A.cur); // keep view
      const base = await A.snap(); const e0 = errsAt();
      const s = await p.evaluate((q) => __A.setSmart(q), sel(c.i));
      rec.from = s.from; rec.to = s.to; if (s.none) rec.note = "no option changes the style here";
      await p.waitForTimeout(c.label.match(/Tilt|Rotation/) ? 500 : 420);
      const after = await A.snap();
      const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
      rec.changed = d.props.slice(0, 12); rec.nChanged = d.props.length;
      rec.setOK = d.props.length > 0;
      if (rec.setOK) {
        Object.assign(rec, await A.check(base, after, d));
        if (!rec.pixels) {   // a second look at every view where the layer has features
          await A.click("redo"); await p.waitForTimeout(40);
          const r2 = await A.checkEverywhere(base, after, d);
          rec.pixels = r2.pixels; rec.view = r2.view; rec.tried = r2.tried; rec.back = rec.back && r2.back;
        }
      }
      else { await A.click("undo"); await p.waitForTimeout(40); }
      rec.errors = p.errs.slice(e0);
      // Back to the start state even if something failed.
      const now = await A.snap();
      if (!A.sameNC(now, base)) rec.drift = true;
    } catch (e) { rec.fail = String(e).slice(0, 200); }
    write(rec);
    if (c.i % 25 === 0) console.log(`set ${c.i}/${controls.length} ${Math.round((Date.now() - t0) / 1000)}s`);
  }

  // 2. Z on every per-zoom control: keyframe at 14, edit at 16 → zoom expression, 14 unchanged.
  await A.jump(0);
  await retag();
  for (const c of controls) {
    if (!pick(c) || !c.hasZ) continue;
    const rec = { pass: "z", i: c.i, path: c.path, label: c.label, kind: c.type };
    try {
      const base = await A.snap(); const e0 = errsAt();
      await p.evaluate((q) => document.querySelector(q).closest(".row").querySelector(".zbtn").click(), sel(c.i));
      await p.waitForTimeout(420);
      await p.evaluate(() => map.jumpTo({ zoom: 16 })); await p.waitForTimeout(60);
      await p.evaluate((q) => __A.setSmart(q), sel(c.i));
      await p.waitForTimeout(420);
      const after = await A.snap();
      const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
      rec.nChanged = d.props.length;
      // Each changed layer property: a zoom expression, same value at 14, different at 16.
      const checks = await p.evaluate(([props, baseS]) => props.filter((x) => x.includes(" · ")).slice(0, 6).map((x) => {
        const [id, pr] = x.split(" · ");
        const now = __A.prop(id, pr);
        const was = JSON.parse(baseS["L:" + id]); const old = was.p[pr] ?? was.y[pr];
        const s = JSON.stringify(now);
        const norm = (x) => Array.isArray(x) && x[0] === "literal" ? JSON.stringify(x[1]) : typeof x === "object" && x !== null ? JSON.stringify(x) : String(x).toLowerCase();
          const eq = (a, b2) => typeof a === "number" && typeof b2 === "number" ? Math.abs(a - b2) < 1e-3 * Math.max(1, Math.abs(a)) : norm(a) === norm(b2);
        return { x, zoomExpr: s.includes('["zoom"]'), same14: eq(__A.valueAtZoom(now, 14), __A.valueAtZoom(old, 14)), diff16: !eq(__A.valueAtZoom(now, 16), __A.valueAtZoom(old, 16)) };
      }), [d.props, base]);
      rec.checks = checks;
      rec.zOK = checks.length > 0 && checks.every((k) => k.zoomExpr && k.same14) && checks.some((k) => k.diff16) || (d.props.length > 0 && checks.length === 0);
      rec.globalOnly = checks.length === 0 ? d.props : undefined;
      await A.click("undo"); await p.waitForTimeout(40); await A.click("undo"); await p.waitForTimeout(40);
      await p.evaluate(() => map.jumpTo({ zoom: 14 })); await p.waitForTimeout(60);
      rec.undoOK = A.sameNC(await A.snap(), base);
      rec.errors = p.errs.slice(e0);
    } catch (e) { rec.fail = String(e).slice(0, 200); }
    write(rec);
  }

  // 3. Per-zoom mode ON: per-zoom controls change at 14 only (12 and 16 keep their value);
  //    the others change everywhere and say so.
  await p.click("#zoomMode");
  for (const c of controls) {
    if (!pick(c) || c.tag === "button") continue;
    const rec = { pass: "zoommode", i: c.i, path: c.path, label: c.label, kind: c.type || c.tag, zoomable: c.hasZ };
    try {
      const base = await A.snap(); const e0 = errsAt();
      await p.evaluate(() => { document.getElementById("status").textContent = ""; });
      await p.evaluate((q) => __A.setSmart(q), sel(c.i));
      await p.waitForTimeout(c.label.match(/Tilt|Rotation/) ? 500 : 420);
      const after = await A.snap();
      const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
      rec.nChanged = d.props.length;
      if (c.hasZ) {
        const checks = await p.evaluate(([props, baseS]) => props.filter((x) => x.includes(" · ")).slice(0, 6).map((x) => {
          const [id, pr] = x.split(" · ");
          const now = __A.prop(id, pr);
          const was = JSON.parse(baseS["L:" + id]); const old = was.p[pr] ?? was.y[pr];
          const norm = (x) => Array.isArray(x) && x[0] === "literal" ? JSON.stringify(x[1]) : typeof x === "object" && x !== null ? JSON.stringify(x) : String(x).toLowerCase();
          const eq = (a, b2) => typeof a === "number" && typeof b2 === "number" ? Math.abs(a - b2) < 1e-3 * Math.max(1, Math.abs(a)) : norm(a) === norm(b2);
          return { x, diff14: !eq(__A.valueAtZoom(now, 14), __A.valueAtZoom(old, 14)), same12: eq(__A.valueAtZoom(now, 12), __A.valueAtZoom(old, 12)), same16: eq(__A.valueAtZoom(now, 16), __A.valueAtZoom(old, 16)) };
        }), [d.props, base]);
        rec.checks = checks;
        // A palette colour can feed several layers; at least one must show the 14-only change, none may change at 12/16.
        rec.zmOK = (checks.length === 0 && d.props.length > 0) || (checks.some((k) => k.diff14) && checks.every((k) => k.same12 && k.same16));
        rec.globalOnly = checks.length === 0 ? d.props : undefined;
      } else {
        rec.note = await p.evaluate(() => document.getElementById("status").textContent);
        rec.zmOK = d.props.length > 0 && /can't change per zoom/.test(rec.note);
      }
      await A.click("undo"); await p.waitForTimeout(c.label.match(/Tilt|Rotation/) ? 450 : 40);
      rec.undoOK = A.sameNC(await A.snap(), base);
      rec.errors = p.errs.slice(e0);
    } catch (e) { rec.fail = String(e).slice(0, 200); }
    write(rec);
  }
  await p.click("#zoomMode");

  // 4. Every stepper: a real click on "+" (or "−" at the top) moves one fine step and changes the style.
  const steppers = controls.filter((c) => c.stepper && pick(c));
  for (const c of steppers) {
    const rec = { pass: "stepper", i: c.i, path: c.path, label: c.label };
    try {
      const base = await A.snap(); const e0 = errsAt();
      const info = await p.evaluate((q) => { const r = document.querySelector(q); return { v: +r.value, max: +r.max, min: +r.min }; }, sel(c.i));
      const which = info.v >= info.max ? 0 : 1;
      const btn = p.locator(`${sel(c.i)}`).locator("xpath=..").locator("button.stp").nth(which);
      await btn.click();
      await p.waitForTimeout(c.label.match(/Tilt|Rotation/) ? 500 : 420);
      const v2 = await p.evaluate((q) => +document.querySelector(q).value, sel(c.i));
      const after = await A.snap();
      const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
      rec.step = +(v2 - info.v).toFixed(4); rec.nChanged = d.props.length;
      rec.stepOK = rec.step !== 0 && d.props.length > 0;
      await A.click("undo"); await p.waitForTimeout(c.label.match(/Tilt|Rotation/) ? 450 : 40);
      rec.undoOK = A.sameNC(await A.snap(), base);
      rec.errors = p.errs.slice(e0);
    } catch (e) { rec.fail = String(e).slice(0, 200); }
    write(rec);
  }
  // Press and hold repeats (on the first three sliders).
  for (const c of steppers.slice(0, 3)) {
    const rec = { pass: "hold", i: c.i, label: c.label };
    const v0 = await p.evaluate((q) => +document.querySelector(q).value, sel(c.i));
    const info = await p.evaluate((q) => { const r = document.querySelector(q); return { v: +r.value, max: +r.max }; }, sel(c.i));
    const btn = p.locator(sel(c.i)).locator("xpath=..").locator("button.stp").nth(info.v > (info.max / 2) ? 0 : 1);
    await btn.scrollIntoViewIfNeeded(); const bb = await btn.boundingBox();
    await p.mouse.move(bb.x + bb.width / 2, bb.y + bb.height / 2); await p.mouse.down(); await p.waitForTimeout(1200); await p.mouse.up();
    const v1 = await p.evaluate((q) => +document.querySelector(q).value, sel(c.i));
    rec.steps = Math.abs(v1 - v0); rec.holdOK = rec.steps > 0; write(rec);
    await p.waitForTimeout(420); await A.click("undo"); await p.waitForTimeout(60);
  }
  console.log("done", Math.round((Date.now() - t0) / 1000), "s errors", p.errs.length);
  await b.close(); srv.close();
})();

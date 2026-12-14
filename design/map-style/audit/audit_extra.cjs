// One-off checks: link round trip, Save E / F, Compare, export, fly-through, zoom bar steppers,
// per-zoom mode banner.
const fs = require("fs");
const { serve, launch, openPage, idle } = require("./common.cjs");
const { out } = require("./lib.cjs");
const W = 1100, H = 760;

(async () => {
  const write = out(process.argv[2]);
  const srv = await serve(); const b = await launch(); const port = srv.address().port;
  const p = await openPage(b, port, { w: W, h: H });
  const helpers = fs.readFileSync(__dirname + "/page_helpers.js", "utf8");
  await p.addScriptTag({ content: helpers });
  await p.click("#edit");
  await p.evaluate(() => __A.simpleControls());
  const snap = () => p.evaluate(() => __A.snap());
  const noCam = (o) => { const { cam, fov, ...r } = o; return r; };
  const same = (a, b2) => JSON.stringify(noCam(a)) === JSON.stringify(noCam(b2));
  const byLabel = (label, tag = "") => p.evaluate(([label, tag]) => {
    const e = [...document.querySelectorAll("#sections [data-a]")].find((x) => __A.simpleControls && (x.getAttribute("aria-label") === label || (x.closest(".row") && (x.closest(".row").querySelector("label, .lbl") || {}).textContent === label)) && (!tag || x.type === tag));
    return e ? `[data-a="${e.dataset.a}"]` : null;
  }, [label, tag]);
  const t = async (name, fn) => { const e0 = p.errs.length; let rec = { pass: "extra", name }; try { Object.assign(rec, await fn()); } catch (e) { rec.ok = false; rec.fail = String(e).slice(0, 300); } rec.errors = p.errs.slice(e0); write(rec); console.log(name, rec.ok); };

  // A set of edits of every kind (Simple colour / slider / switch / list / zoom range / per zoom, Pro property / filter / added layer).
  const base = await snap();
  await t("make edits", async () => {
    for (const [label, tag] of [["Water (lakes, sea)", "color"], ["Road width (all roads)", "range"], ["Coastline glow", "checkbox"], ["Font", "select-one"]]) {
      const q = await byLabel(label, tag); await p.evaluate((q) => __A.setDifferent(q), q); await p.waitForTimeout(450);
    }
    const qz = await p.evaluate(() => { const e = [...document.querySelectorAll('#sections input[type="number"]')].find((x) => /from zoom/.test(x.getAttribute("aria-label") || "")); return e ? `[data-a="${e.dataset.a}"]` : null; });
    await p.evaluate((q) => __A.setDifferent(q), qz); await p.waitForTimeout(450);
    // Per zoom on the motorway width: Z at 14, a new value at 16.
    const qm = await byLabel("Motorway: width", "range");
    await p.evaluate((q) => document.querySelector(q).closest(".row").querySelector(".zbtn").click(), qm); await p.waitForTimeout(450);
    await p.evaluate(() => map.jumpTo({ zoom: 16 })); await p.evaluate((q) => __A.setDifferent(q), qm); await p.waitForTimeout(450);
    await p.evaluate(() => map.jumpTo({ zoom: 14 }));
    // Pro: a property, a filter and an added layer.
    await p.click("#tabPro"); await p.waitForFunction(() => document.querySelectorAll("#proLayers li").length > 10);
    await p.evaluate(() => {
      const s = __movera.settings; s.X = s.X || { props: {}, filters: {}, added: [], order: [] };
      s.X.props = s.X.props || {}; s.X.filters = s.X.filters || {}; s.X.added = s.X.added || [];
      s.X.props.road_motorway = { "paint:line-color": "#00AA00" };
      s.X.filters.poi_food = ["==", ["get", "class"], "cafe"];
      s.X.added.push({ id: "audit_circle", type: "circle", source: "openmaptiles", "source-layer": "poi", paint: { "circle-color": "#FF00FF", "circle-radius": 5 }, metadata: { "movera:added": true, "movera:title": "Audit circles" } });
      __movera.changed(); __movera.syncAll();
    });
    await p.waitForTimeout(450); await p.click("#tabSimple");
    const after = await snap();
    const d = await p.evaluate(([a, b2]) => __A.diff(a, b2), [base, after]);
    return { ok: d.props.length > 10, nChanged: d.props.length };
  });
  const edited = await snap();

  await t("link round trip", async () => {
    const url = await p.evaluate(() => __movera.link());
    const hash = url.slice(url.indexOf("#"));
    const q = await openPage(b, port, { w: W, h: H, q: "", hash });
    await q.addScriptTag({ content: helpers });
    const s2 = await q.evaluate(() => __A.snap());
    const d = await q.evaluate(([a, b2]) => __A.diff(a, b2), [edited, s2]);
    const set2 = await q.evaluate(() => JSON.stringify(__movera.settings));
    const set1 = await p.evaluate(() => JSON.stringify(__movera.settings));
    const errs = q.errs.slice(); await q.context().close();
    return { ok: same(edited, s2) && JSON.parse(set1).X && set1.length > 0, linkLength: url.length, diff: d.props.slice(0, 8).filter((x) => x !== "cam" && x !== "fov"), settingsEqual: JSON.stringify(JSON.parse(set1)) === JSON.stringify(JSON.parse(set2)), pageErrors: errs };
  });

  await t("save ★1, reload preset, open ★1", async () => {
    await p.click("#saveS1"); await p.waitForTimeout(450);
    const eShown = await p.evaluate(() => !document.querySelector('#variants [data-variant="S1"]').hidden);
    await p.click('#variants [data-variant="D"]'); await p.waitForTimeout(450);
    const plain = await snap();
    await p.click('#variants [data-variant="S1"]'); await p.waitForTimeout(450);
    const e = await snap();
    return { ok: eShown && !same(plain, edited) && same(e, edited), eShown, dDiffers: !same(plain, edited), eEqualsEdited: same(e, edited) };
  });
  await t("save ★2 (different), ★1 and ★2 kept apart", async () => {
    const q = await byLabel("Water (lakes, sea)", "color");
    await p.evaluate((q) => { const e = document.querySelector(q); e.value = "#123456"; __A.fire(e, "input", "change"); }, q); await p.waitForTimeout(450);
    const f = await snap();
    await p.click("#saveS2"); await p.waitForTimeout(450);
    await p.click('#variants [data-variant="S1"]'); await p.waitForTimeout(450); const e = await snap();
    await p.click('#variants [data-variant="S2"]'); await p.waitForTimeout(450); const f2 = await snap();
    return { ok: same(e, edited) && same(f2, f) && !same(e, f), eKept: same(e, edited), fKept: same(f2, f) };
  });
  await t("undo / redo across preset switch", async () => {
    const before = await snap();
    await p.click('#variants [data-variant="A"]'); await p.waitForTimeout(450);
    const a = await snap();
    await p.click("#undo"); await p.waitForTimeout(100); const u = await snap();
    await p.click("#redo"); await p.waitForTimeout(100); const r = await snap();
    await p.click("#undo"); await p.waitForTimeout(100);
    return { ok: !same(a, before) && same(u, before) && same(r, a) };
  });
  await t("compare", async () => {
    await p.click("#compareBtn"); await p.waitForTimeout(500); await idle(p);
    const st = await p.evaluate(() => ({ pressed: document.getElementById("compareBtn").getAttribute("aria-pressed"), label: document.getElementById("compareLabel").textContent, canvases: document.querySelectorAll(".maplibregl-canvas").length, split: !!document.getElementById("split") && getComputedStyle(document.getElementById("split")).display !== "none" }));
    await p.waitForTimeout(1500);
    const shot = await p.screenshot({ path: require("path").join(require("os").tmpdir(), "movera-compare.png") });
    await p.click("#compareBtn"); await p.waitForTimeout(400);
    const off = await p.evaluate(() => ({ pressed: document.getElementById("compareBtn").getAttribute("aria-pressed"), canvases: document.querySelectorAll(".maplibregl-canvas").length }));
    return { ok: st.pressed === "true" && st.canvases === 2 && off.pressed === "false" && off.canvases === 1, on: st, off };
  });
  await t("export", async () => {
    const [dl] = await Promise.all([p.waitForEvent("download"), p.click("#export")]);
    const fp = require("path").join(require("os").tmpdir(), "movera-export.json"); await dl.saveAs(fp);
    const ex = JSON.parse(fs.readFileSync(fp, "utf8"));
    const live = await p.evaluate(() => map.getStyle().layers.filter((l) => !l.id.startsWith("inspect-")).map((l) => JSON.stringify(l)));
    const same = JSON.stringify(ex.layers.map((l) => JSON.stringify(l))) === JSON.stringify(live);
    // The file loads on its own in a plain MapLibre map, without errors.
    const loads = await p.evaluate(async (style) => {
      const d = document.createElement("div"); d.style.cssText = "position:fixed;left:0;top:0;width:300px;height:200px"; document.body.append(d);
      const errs = []; const m2 = new maplibregl.Map({ container: d, style, center: [18.07, 59.33], zoom: 13 });
      m2.on("error", (e) => errs.push(String(e.error && e.error.message || e)));
      await new Promise((r) => { m2.once("idle", r); setTimeout(r, 20000); });
      const n = m2.getStyle().layers.length; m2.remove(); d.remove(); return { n, errs };
    }, ex);
    return { ok: same && !ex.layers.some((l) => l.id.startsWith("inspect-")) && loads.errs.length === 0, layers: ex.layers.length, sameAsMap: same, standalone: loads };
  });
  await t("fly-through", async () => {
    const q = await p.evaluate(() => { const e = [...document.querySelectorAll("#sections button")].find((x) => /Fly-through/.test(x.textContent)); e.dataset.fly = "1"; return true; });
    const c0 = await p.evaluate(() => [map.getCenter().lng, map.getPitch()]);
    await p.evaluate(() => document.querySelector('[data-fly="1"]').click());
    await p.waitForTimeout(4000);
    const c1 = await p.evaluate(() => [map.getCenter().lng, map.getPitch(), document.querySelector('[data-fly="1"]').textContent]);
    await p.evaluate(() => document.querySelector('[data-fly="1"]').click()); await p.waitForTimeout(800);
    const c2 = await p.evaluate(() => document.querySelector('[data-fly="1"]').textContent);
    return { ok: c1[0] !== c0[0] && c1[1] > 30, moved: c1, buttonAfterStop: c2 };
  });
  await t("zoom bar − / + / exact / hold", async () => {
    await p.evaluate(() => map.jumpTo({ zoom: 14, pitch: 0, bearing: 0 })); await p.waitForTimeout(200);
    const plus = p.locator(".zline > button.stp").nth(1), minus = p.locator(".zline > button.stp").nth(0);
    await plus.click(); await p.waitForTimeout(200); const z1 = await p.evaluate(() => map.getZoom());
    await minus.click(); await minus.click(); await p.waitForTimeout(200); const z2 = await p.evaluate(() => map.getZoom());
    await p.fill("#zoomExact", "12.3"); await p.press("#zoomExact", "Enter"); await p.locator("#zoomExact").blur(); await p.waitForTimeout(200);
    const z3 = await p.evaluate(() => map.getZoom());
    const bb = await plus.boundingBox(); await p.mouse.move(bb.x + bb.width / 2, bb.y + bb.height / 2); await p.mouse.down(); await p.waitForTimeout(1000); await p.mouse.up();
    const z4 = await p.evaluate(() => map.getZoom());
    const shown = await p.evaluate(() => document.getElementById("zoomExact").value);
    return { ok: Math.abs(z1 - 14.5) < 0.01 && Math.abs(z2 - 13.5) < 0.01 && Math.abs(z3 - 12.3) < 0.01 && z4 > 13.5, z1, z2, z3, held: z4, box: shown };
  });
  await t("per-zoom mode banner and undo", async () => {
    await p.evaluate(() => map.jumpTo({ zoom: 15 })); await p.waitForTimeout(100);
    await p.click("#zoomMode"); await p.waitForTimeout(100);
    const s1 = await p.evaluate(() => ({ btn: document.getElementById("zoomMode").textContent, banner: document.getElementById("zoomBanner").textContent, shown: getComputedStyle(document.getElementById("zoomBanner")).display !== "none" }));
    await p.evaluate(() => map.jumpTo({ zoom: 12.5 })); await p.waitForTimeout(100);
    const s2 = await p.evaluate(() => document.getElementById("zoomBanner").textContent);
    await p.click("#zoomMode");
    const s3 = await p.evaluate(() => ({ btn: document.getElementById("zoomMode").textContent, shown: getComputedStyle(document.getElementById("zoomBanner")).display !== "none" }));
    return { ok: s1.btn === "Save at this zoom: ON" && s1.banner === "Editing zoom 15.0 only" && s1.shown && s2 === "Editing zoom 12.5 only" && s3.btn === "Save at this zoom: OFF" && !s3.shown, s1, s2, s3 };
  });
  console.log("errors", p.errs);
  await b.close(); srv.close();
})();

// Shared audit steps: views, idle, screenshots, pixel diff, undo/redo.
const fs = require("fs");
const { PNG } = require("pngjs");
const { idle } = require("./common.cjs");

const VIEWS = [
  { n: "Stockholm z14", c: [18.0686, 59.3293], z: 14, p: 0 },
  { n: "Stockholm z16.5", c: [18.0686, 59.333], z: 16.5, p: 0 },
  { n: "Stockholm z11", c: [18.07, 59.33], z: 11, p: 0 },
  { n: "Södertälje z12.5", c: [17.625, 59.195], z: 12.5, p: 0 },
  { n: "Paris z13", c: [2.35, 48.857], z: 13, p: 0 },
  { n: "Europe z5.5", c: [12, 55], z: 5.5, p: 0 },
  { n: "World z2.5", c: [10, 35], z: 2.5, p: 0 },
  { n: "Stockholm 3D z16 pitch 60", c: [18.0686, 59.333], z: 16, p: 60 },
  { n: "Chamonix z11 pitch 60", c: [6.87, 45.88], z: 11, p: 60 },
  { n: "Arcachon z12.5", c: [-1.2, 44.6], z: 12.5, p: 0 },
  { n: "Stockholm z18", c: [18.0712, 59.3326], z: 18, p: 0 },
  { n: "Stockholm 3D z15.5 pitch 80", c: [18.0686, 59.33], z: 15.5, p: 80 },
];
const GLOBAL_VIEW = { light: 7, sky: 11, fov: 7, terrain: 8 };

function makeAudit(p, clip) {
  let cur = 0;
  const viewCache = {};
  const jump = async (i) => {
    if (i === cur) return;
    const v = VIEWS[i];
    await p.evaluate((v) => { map.setMaxZoom(19); map.jumpTo({ center: v.c, zoom: v.z, pitch: v.p, bearing: 0 }); }, v);
    cur = i; await idle(p, 20000);
  };
  const shot = async () => PNG.sync.read(await p.screenshot({ clip }));
  const pixdiff = (a, b) => {
    let n = 0;
    for (let i = 0; i < a.data.length; i += 4) {
      if (Math.abs(a.data[i] - b.data[i]) > 16 || Math.abs(a.data[i + 1] - b.data[i + 1]) > 16 || Math.abs(a.data[i + 2] - b.data[i + 2]) > 16) n++;
    }
    return n;
  };
  const snap = () => p.evaluate(() => __A.snap());
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  const noCam = (o) => { const { cam, ...r } = o; return r; };
  const sameNC = (a, b) => same(noCam(a), noCam(b));
  const click = (id) => p.evaluate((id) => document.getElementById(id).click(), id);
  // A view where `ids` have features on screen (in the current state); cached per layer set.
  // Views are tried in a fixed order (Stockholm first); the first with 3+ features wins, else the best.
  const FIXED = { background: 0, hillshade: 8 };
  async function viewFor(d) {
    const globals = d.props.filter((x) => !x.includes(" · "));
    if (!d.ids.length && globals.length) { const g = GLOBAL_VIEW[globals.find((x) => GLOBAL_VIEW[x] !== undefined)]; if (g !== undefined) { await jump(g); return VIEWS[g].n; } return VIEWS[cur].n; }
    const fixed = d.ids.find((id) => FIXED[id] !== undefined);
    if (fixed) { await jump(FIXED[fixed]); return VIEWS[cur].n; }
    const key = d.ids.slice().sort().join(",");
    const tryIdx = async (i) => { await jump(i); return p.evaluate((ids) => __A.rendered(ids), d.ids); };
    if (viewCache[key] !== undefined) { await jump(viewCache[key] >= 0 ? viewCache[key] : 0); return viewCache[key] >= 0 ? VIEWS[viewCache[key]].n : null; }
    if (d.ids.length > 1) for (const id of d.ids) if (viewCache[id] >= 0 && (await tryIdx(viewCache[id])) >= 3) { viewCache[key] = cur; return VIEWS[cur].n; }
    let best = -1, bestN = 0;
    for (let i = 0; i < VIEWS.length; i++) {
      const n = await tryIdx(i);
      if (n > bestN) { best = i; bestN = n; }
      if (n >= 3) break;
    }
    viewCache[key] = best;
    if (d.ids.length === 1) viewCache[d.ids[0]] = best;
    await jump(best >= 0 ? best : 0);
    return best >= 0 ? VIEWS[best].n : null;
  }
  // The change is applied now. Check undo, find a view, compare pixels, check redo, undo again.
  async function check(base, after, d) {
    const r = {};
    const camWait = d.props.includes("cam") ? 450 : 30;
    await click("undo"); await p.waitForTimeout(camWait);
    const u = await snap(); r.undo = same(u, base);
    // A layer hidden before the change (turned on by it) is looked for with the change on.
    const hiddenBefore = d.ids.length && (await p.evaluate((ids) => __A.visibleNow(ids).length === 0, d.ids));
    if (hiddenBefore) { await click("redo"); await p.waitForTimeout(30); }
    r.view = await viewFor(d);
    if (hiddenBefore) { await click("undo"); await p.waitForTimeout(30); }
    await idle(p); const A = await shot();
    await click("redo"); await p.waitForTimeout(camWait);
    const rd = await snap(); r.redo = d.props.includes("cam") ? sameNC(rd, after) : sameNC(rd, after);
    await idle(p); const B = await shot();
    r.pixels = pixdiff(A, B);
    await click("undo"); await p.waitForTimeout(camWait);
    r.back = sameNC(await snap(), base);
    return r;
  }
  // Like check(), but tries every view where the layers have features (most first) until pixels change.
  async function checkEverywhere(base, after, d) {
    const r = { tried: [] };
    await click("undo"); await p.waitForTimeout(40);
    const hidden = d.ids.length && (await p.evaluate((ids) => __A.visibleNow(ids).length === 0, d.ids));
    const counts = [];
    for (let i = 0; i < VIEWS.length; i++) {
      await jump(i);
      if (hidden) { await click("redo"); await p.waitForTimeout(40); }
      const n = d.ids.length ? await p.evaluate((ids) => __A.rendered(ids), d.ids) : 1;
      if (hidden) { await click("undo"); await p.waitForTimeout(40); }
      if (n > 0) counts.push([i, n]);
    }
    counts.sort((a, b) => b[1] - a[1]);
    r.pixels = 0;
    for (const [i] of counts) {
      await jump(i); await idle(p); const A = await shot();
      await click("redo"); await p.waitForTimeout(40); await idle(p); const B = await shot();
      const px = pixdiff(A, B);
      await click("undo"); await p.waitForTimeout(40);
      r.tried.push(VIEWS[i].n);
      if (px > 0) { r.pixels = px; r.view = VIEWS[i].n; break; }
    }
    if (!counts.length) r.view = null;
    else if (!r.pixels) r.view = r.tried[0];
    r.back = sameNC(await snap(), base);
    return r;
  }
  return { jump, shot, pixdiff, snap, same, sameNC, click, viewFor, check, checkEverywhere, get cur() { return cur; } };
}

const out = (file) => { const fd = fs.openSync(file, "w"); return (o) => fs.writeSync(fd, JSON.stringify(o) + "\n"); };
module.exports = { VIEWS, makeAudit, out };

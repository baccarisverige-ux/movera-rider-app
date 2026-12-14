// Injected into the editor page by the audit scripts.
window.__A = (function () {
  const snap = () => {
    const s = map.getStyle(); const o = {};
    for (const l of s.layers) {
      if (l.id.startsWith("inspect-")) continue;
      o["L:" + l.id] = JSON.stringify({ p: l.paint || {}, y: l.layout || {}, f: l.filter || null, mn: l.minzoom ?? 0, mx: l.maxzoom ?? 24 });
    }
    o.light = JSON.stringify((map.getLight && map.getLight()) || s.light || null);
    o.sky = JSON.stringify((map.getSky && map.getSky()) || s.sky || null);
    o.terrain = JSON.stringify(map.getTerrain() || null);
    o.fov = String(Math.round((map.transform.fov || 0) * 100) / 100);
    o.cam = `${Math.round(map.getPitch())},${Math.round(map.getBearing())}`;
    o.order = s.layers.filter((l) => !l.id.startsWith("inspect-")).map((l) => l.id).join(",");
    return o;
  };
  // Which properties differ, as "layer · prop" strings, plus the changed layer ids.
  const diff = (a, b) => {
    const out = [], ids = new Set();
    for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
      if (a[k] === b[k]) continue;
      if (!k.startsWith("L:")) { out.push(k); continue; }
      const id = k.slice(2); ids.add(id);
      const x = a[k] ? JSON.parse(a[k]) : { p: {}, y: {} }, y = b[k] ? JSON.parse(b[k]) : { p: {}, y: {} };
      for (const part of ["p", "y"]) for (const pr of new Set([...Object.keys(x[part] || {}), ...Object.keys(y[part] || {})]))
        if (JSON.stringify(x[part][pr]) !== JSON.stringify(y[part][pr])) out.push(`${id} · ${pr}`);
      if (JSON.stringify(x.f) !== JSON.stringify(y.f)) out.push(`${id} · filter`);
      if (x.mn !== y.mn) out.push(`${id} · minzoom`);
      if (x.mx !== y.mx) out.push(`${id} · maxzoom`);
    }
    return { props: out, ids: [...ids] };
  };
  const rendered = (ids) => {
    const have = ids.filter((id) => map.getLayer(id));
    if (!have.length) return 0;
    try { return map.queryRenderedFeatures({ layers: have }).length; } catch (e) { return 0; }
  };
  const visibleNow = (ids) => ids.filter((id) => map.getLayer(id) && map.getLayoutProperty(id, "visibility") !== "none");
  const pathOf = (el) => {
    const parts = [];
    for (let d = el.closest("details"); d; d = d.parentElement && d.parentElement.closest("details")) {
      const s = d.querySelector(":scope > summary"); if (s) parts.unshift(s.textContent.trim());
    }
    return parts.join(" › ");
  };
  const labelOf = (el) => {
    const row = el.closest(".row");
    const l = row && (row.querySelector("label, .lbl"));
    return el.getAttribute("aria-label") || (l ? l.textContent.trim() : "") || el.textContent.trim() || el.id;
  };
  // Every Simple control, tagged with data-a so the audit can find it again.
  const simpleControls = () => {
    document.querySelectorAll("#sections details").forEach((d) => (d.open = true));
    const els = [...document.querySelectorAll("#sections input, #sections select, #sections button")]
      .filter((e) => !e.classList.contains("stp") && !e.classList.contains("zbtn") && !e.classList.contains("zmode") && !e.classList.contains("exact")
        && !e.classList.contains("cmore") && e.type !== "file");
    return els.map((e, i) => {
      e.dataset.a = String(i);
      const row = e.closest(".row");
      return {
        i, tag: e.tagName.toLowerCase(), type: e.type || "", path: pathOf(e), label: labelOf(e),
        hasZ: !!(row && row.querySelector(".zbtn")), stepper: !!e.closest(".stepper"),
        min: e.min, max: e.max, step: e.step, value: e.type === "checkbox" ? e.checked : e.value,
        options: e.tagName === "SELECT" ? [...e.options].map((o) => o.value) : null,
        text: e.tagName === "BUTTON" ? e.textContent.trim() : "",
      };
    });
  };
  const fire = (e, ...evs) => evs.forEach((t) => e.dispatchEvent(new Event(t, { bubbles: true })));
  // Give control i a clearly different value, the way a person would (through its own events).
  const setDifferent = (sel) => {
    const e = document.querySelector(sel);
    if (!e) return { ok: false, why: "gone" };
    if (e.type === "color") {
      const v = e.value.toUpperCase();
      const to = v === "#FF00FF" ? "#00C8FF" : "#FF00FF";
      e.value = to; fire(e, "input", "change"); return { ok: true, from: v, to };
    }
    if (e.type === "range") {
      const min = +e.min, max = +e.max, v = +e.value;
      let to = v > (min + max) / 2 ? min + (max - min) * 0.1 : max - (max - min) * 0.1;
      e.value = to; to = +e.value;
      if (to === v) { e.value = v === max ? min : max; to = +e.value; }
      fire(e, "input", "change"); return { ok: true, from: v, to };
    }
    if (e.type === "checkbox") { e.checked = !e.checked; fire(e, "change"); return { ok: true, from: !e.checked, to: e.checked }; }
    if (e.tagName === "SELECT") {
      const opts = [...e.options].map((o) => o.value), v = e.value;
      const to = opts[(opts.indexOf(v) + 1) % opts.length];
      e.value = to; fire(e, "change"); return { ok: true, from: v, to };
    }
    if (e.type === "number") {
      const v = e.value === "" ? null : +e.value;
      const to = v === null ? 3 : (v >= 12 ? v - 4 : v + 4);
      e.value = to; fire(e, "input", "change"); return { ok: true, from: v, to };
    }
    return { ok: false, why: `no setter for ${e.tagName} ${e.type}` };
  };
  // Like setDifferent, but a list tries its options until one changes the style, and a
  // "visible from / to zoom" box hides the layer at every test view (from 19, to 1).
  const setSmart = (sel) => {
    const e = document.querySelector(sel);
    if (!e) return { ok: false, why: "gone" };
    if (e.tagName === "SELECT") {
      const base = JSON.stringify(snap()), v = e.value;
      // From the end of the list: the most different choice first ("dash-dot" before "solid").
      for (const o of [...e.options].map((x) => x.value).filter((x) => x !== v).reverse()) {
        e.value = o; fire(e, "change");
        if (JSON.stringify(snap()) !== base) return { ok: true, from: v, to: o };
      }
      e.value = v; fire(e, "change");
      return { ok: true, from: v, to: v, none: true };
    }
    if (e.type === "number" && /from zoom/.test(e.getAttribute("aria-label") || "")) { const v = e.value; e.value = 19; fire(e, "input", "change"); return { ok: true, from: v, to: 19 }; }
    if (e.type === "number" && /to zoom/.test(e.getAttribute("aria-label") || "")) { const v = e.value; e.value = 1; fire(e, "input", "change"); return { ok: true, from: v, to: 1 }; }
    return setDifferent(sel);
  };
  // Expression value at an integer zoom (interpolate / step over ["zoom"], or a constant).
  const valueAtZoom = (v, z) => {
    if (!Array.isArray(v)) return v;
    if (v[0] === "interpolate" && JSON.stringify(v[2]) === '["zoom"]') {
      const st = []; for (let i = 3; i < v.length; i += 2) st.push([v[i], v[i + 1]]);
      if (z <= st[0][0]) return st[0][1];
      if (z >= st[st.length - 1][0]) return st[st.length - 1][1];
      for (let i = 0; i < st.length - 1; i++) {
        const [z0, a] = st[i], [z1, b] = st[i + 1];
        if (z >= z0 && z <= z1) {
          if (z === z0) return a; if (z === z1) return b;
          if (typeof a !== "number" || typeof b !== "number") return a;
          let t = (z - z0) / (z1 - z0);
          if (v[1][0] === "exponential" && v[1][1] !== 1) { const B = v[1][1]; t = (Math.pow(B, z - z0) - 1) / (Math.pow(B, z1 - z0) - 1); }
          return a + (b - a) * t;
        }
      }
    }
    if (v[0] === "step" && JSON.stringify(v[1]) === '["zoom"]') {
      let out = v[2]; for (let i = 3; i < v.length; i += 2) if (z >= v[i]) out = v[i + 1]; return out;
    }
    return JSON.stringify(v);
  };
  const prop = (id, p) => {
    const l = map.getStyle().layers.find((x) => x.id === id); if (!l) return undefined;
    return (l.paint && l.paint[p]) ?? (l.layout && l.layout[p]);
  };
  const hits = (sel) => {
    const e = document.querySelector(sel); if (!e) return { ok: false, why: "gone" };
    e.scrollIntoView({ block: "center" });
    const r = e.getBoundingClientRect();
    const x = r.left + r.width / 2, y = r.top + r.height / 2;
    const at = document.elementFromPoint(x, y);
    const ok = !!at && (at === e || e.contains(at) || (at.tagName === "LABEL" && at.htmlFor === e.id));
    return { ok, w: Math.round(r.width), h: Math.round(r.height), x: Math.round(x), y: Math.round(y), vw: innerWidth, vh: innerHeight,
      at: at ? `${at.tagName}.${at.className}` : null };
  };
  return { snap, diff, rendered, visibleNow, simpleControls, setDifferent, setSmart, valueAtZoom, prop, hits, fire };
})();

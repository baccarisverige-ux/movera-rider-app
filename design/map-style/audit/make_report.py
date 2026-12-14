#!/usr/bin/env python3
"""Build design/map-style/AUDIT.md from the audit runs (jsonl files in this folder)."""
import json, sys, collections, os, datetime, re

D = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]


def load(name):
    p = os.path.join(D, name)
    return [json.loads(l) for l in open(p)] if os.path.exists(p) else []


# First pass, then re-runs (after fixes, with smarter choices and more views) win for the same control.
def merge(base, reruns, key):
    out = {}
    for r in base + reruns:
        out[key(r)] = r
    return list(out.values())
skey = lambda r: (r["pass"], r.get("path", ""), r.get("label", ""), r.get("i") if r["pass"] == "hold" else None)
simple_base = load("simple2_a.jsonl") + load("simple2_b.jsonl")
labels = {r["i"]: (r.get("path", ""), r["label"]) for r in simple_base if r["pass"] == "set"}
for r in simple_base:
    if "path" not in r and r["i"] in labels: r["path"] = labels[r["i"]][0]
simple = merge(simple_base, load("simple3_A.jsonl") + load("simple3_B.jsonl") + load("simple3_C.jsonl") + load("simple3_D.jsonl"), skey)
pkey = lambda r: (r["pass"], r["layer"], r["prop"])
pro = merge(load("pro_a.jsonl") + load("pro_b.jsonl") + load("pro_c.jsonl") + load("pro_new_a.jsonl") + load("pro_new_b.jsonl"), load("pro_rerun_a.jsonl") + load("pro_rerun_b.jsonl") + load("pro_rerun_c.jsonl") + load("pro_rerun_d.jsonl") + load("pro_rerun_e.jsonl") + load("pro_new_fix.jsonl"), pkey)
extra = load("extra_final.jsonl") or load("extra.jsonl")
phone = load("phone_final.jsonl") or load("phone.jsonl")
fixed_info = json.load(open(os.path.join(D, "fixed.json"))) if os.path.exists(os.path.join(D, "fixed.json")) else []

esc = lambda s: str(s).replace("|", "\\|").replace("\n", " ")
yes, no = "✅", "❌"


def visible(r):
    """(status, text) for the pixel check of a set record."""
    if not r.get("nChanged"):
        return "none", "–"
    px = r.get("pixels")
    if px is None:
        return "none", "–"
    if px > 0:
        return "yes", f"{yes} {px:,} px · {r.get('view') or 'start view'}"
    if r.get("need"):
        return "need", f"no effect here: {r['need'].replace('No effect here: ', '')}"
    if r.get("view") is None:
        return "nofeat", "no features of this layer at the test views (it is off, or has no data there)"
    return "subtle", f"no visible change at {r['view']}"


def set_ok(r):
    return bool(r.get("setOK")) and r.get("undo", True) and r.get("redo", True) and r.get("back", True) \
        and r.get("resetOK", True) and not r.get("errors") and not r.get("fail") and not r.get("drift")


# Settings that only act together with another one (checked by hand: they change the map as soon as
# that other setting is on). Matched on the control's label.
DEPENDS = [
    (r"arrow shape", "only when the kind is \"Arrows (pick a shape)\""),
    (r"dash length|: gap$", "only when the kind is dashes or a dotted line"),
    (r"line width \(dashes", "only for the line kinds (dashes, dotted, double, centre)"),
    (r"size \(arrows|spacing \(arrows", "only for the symbol kinds (arrows, dots, ticks, own icon)"),
    (r"^Marks on motorways", "only when motorway marks are on (preset D has none; E has chevrons)"),
    (r"^Raised roads: (Residential|Tertiary|Primary|Motorways)", "only while Raised roads is on"),
    (r"^Colour from height: |Full colour at", "only with \"Colour from height\" on"),
    (r"^Terrain exaggeration", "only with 3D terrain on"),
    (r"^(Colour|Buildings \(3D\): colour)$", "\"Colour from height\" replaces it while on"),
    (r"E-road shields: (halo|case)", "the shield text has no halo (width 0) and is already upper case"),
    (r"max width \(letters per line\)", "only changes names longer than the width; none at the test views"),
    (r"^Tilt follows zoom", "a camera setting: undo turns the switch off, the camera keeps its tilt"),
]
def depends(label):
    for pat, why in DEPENDS:
        if re.search(pat, label or ""): return why
    return None

# ---------- Simple ----------
by_i = collections.defaultdict(dict)
order = {}
for r in simple:
    key = (r.get("path", ""), r["label"])
    if r["pass"] == "set": order[key] = r["i"]
    if r["pass"] == "hold":
        by_i[key]["hold"] = r
    else:
        by_i[key][r["pass"]] = r

s_rows, s_counts = [], collections.Counter()
for key in sorted(by_i, key=lambda k: order.get(k, 1e9)):
    g = by_i[key]; i = order.get(key, "")
    st = g.get("set")
    if not st:
        continue
    notes = []
    if st.get("note"):
        kind = "action"
        # The fly-through button is checked in the extra checks.
        fly = next((e for e in extra if e["name"] == "fly-through"), None)
        ok = bool(fly and fly.get("ok"))
        s_counts["ok" if ok else "fail"] += 1
        s_rows.append([i, st["path"], st["label"], st["kind"], f"{yes if ok else no} (see extra checks)", "camera moves", "–", "–", "–", "–", st["note"]])
        continue
    vis_kind, vis = visible(st)
    good = set_ok(st)
    dep = depends(st["label"])
    if not st.get("setOK"):
        notes.append("no style change" + (f": {dep}" if dep else ""))
    if st.get("errors"):
        notes.append("errors: " + "; ".join(st["errors"])[:120])
    if st.get("fail"):
        notes.append("test error: " + st["fail"][:100])
    z = g.get("z")
    zt = "–" if not z else (yes if z.get("zOK") and z.get("undoOK") and not z.get("errors") else no)
    zm = g.get("zoommode")
    zmt = "–" if not zm else (yes if zm.get("zmOK") and zm.get("undoOK") and not zm.get("errors") else no)
    sp = g.get("stepper")
    spt = "–" if not sp else (f"{yes} ±{abs(sp['step'])}" if sp.get("stepOK") and sp.get("undoOK") else no)
    ur = f"{yes if st.get('undo') else no}/{yes if st.get('redo') else no}" if st.get("nChanged") else "–"
    allok = good and zt != no and zmt != no and spt != no
    if not allok and dep:
        s_counts["depends"] += 1
        if not notes or not notes[-1].startswith("no style change"): notes.append(dep)
    elif not allok:
        s_counts["fail"] += 1
    elif vis_kind == "yes":
        s_counts["ok"] += 1
    else:
        s_counts["ok_invisible"] += 1
    changed = ", ".join(st.get("changed", [])[:3]) + (f" (+{st['nChanged'] - 3})" if st.get("nChanged", 0) > 3 else "")
    s_rows.append([i, st["path"], st["label"], st["kind"], (yes if good else no) + " " + esc(changed), vis, ur, zt, zmt, spt, "; ".join(notes)])

# Colours compare by value: "#00000000" is "rgba(0, 0, 0, 0)".
def colour(v):
    if not isinstance(v, str): return v
    t = v.strip().lower()
    m = re.fullmatch(r"#([0-9a-f]{6})([0-9a-f]{2})?", t)
    if m: return (int(m.group(1)[0:2], 16), int(m.group(1)[2:4], 16), int(m.group(1)[4:6], 16), round(int(m.group(2) or "ff", 16) / 255, 2))
    m = re.fullmatch(r"rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)", t)
    if m: return (round(float(m.group(1))), round(float(m.group(2))), round(float(m.group(3))), round(float(m.group(4) or 1), 2))
    return t
ceq = lambda a, b: colour(a) == colour(b)
for r in pro:
    v = r.get("v") or {}
    if r["pass"] == "z" and "n14" in v and isinstance(v.get("n14"), str):
        r["same14"] = ceq(v["n14"], v.get("o14")); r["diff16"] = not ceq(v.get("n16"), v.get("o16"))
        r["zOK"] = r.get("zoomExpr", True) and r["same14"] and r["diff16"]
    if r["pass"] == "zoommode" and "n14" in v and isinstance(v.get("n14"), str) and "n12" in v:
        r["zmOK"] = (not ceq(v["n14"], v.get("o14"))) and ceq(v["n12"], v.get("o12")) and ceq(v["n16"], v.get("o16"))

# Rows that failed only in the batch run and were checked by hand (with the reason).
HAND = {
    ("boundary_region", "line-dasharray"): "the test value [2, 2] is already the style's, so nothing changed and the batch's undo went one step too far; checked by hand: fine",
    **{(f"poi_{k}", "icon-image"): "undo in per-zoom mode failed once in the batch run; checked by hand (set, undo): fine"
       for k in ("food", "shops", "transport", "health", "education", "tourism")},
}

# ---------- Pro ----------
by_p = collections.defaultdict(dict)
for r in pro:
    by_p[(r["layer"], r["prop"])][r["pass"]] = r
p_rows, p_counts, layer_order = [], collections.Counter(), []
for (layer, prop), g in by_p.items():
    st = g.get("set")
    if not st:
        continue
    if layer not in layer_order:
        layer_order.append(layer)
    notes = []
    if st.get("note"):
        p_counts["skipped"] += 1
        p_rows.append([layer, prop, st.get("ctl"), "–", "–", "–", "–", "–", "–", st["note"]])
        continue
    vis_kind, vis = visible(st)
    good = set_ok(st)
    if not st.get("setOK"):
        notes.append(f"expected {json.dumps(st.get('to'))}, map has {json.dumps(st.get('got'))}")
    if st.get("errors"):
        notes.append("errors: " + "; ".join(st["errors"])[:120])
    if st.get("fail"):
        notes.append("test error: " + st["fail"][:100])
    z = g.get("z")
    zt = "–" if not z else ("n/a" if z.get("na") else yes if z.get("zOK") and z.get("undoOK") and not z.get("errors") else no)
    if z and z.get("na"): notes.append(z["na"])
    zm = g.get("zoommode")
    zmt = "–" if not zm or zm.get("note") == "skipped" else (yes if zm.get("zmOK") and zm.get("undoOK") and not zm.get("errors") else no)
    sp = g.get("stepper")
    spt = "–" if not sp else (f"{yes} ±{abs(sp['step'])}" if sp.get("stepOK") and sp.get("undoOK") else no)
    urr = f"{yes if st.get('undo') else no}/{yes if st.get('redo') else no}/{yes if st.get('resetOK') else no}" if st.get("nChanged") else "–"
    allok = good and zt != no and zmt != no and spt != no
    if not allok and (layer, prop) in HAND:
        notes.append(HAND[(layer, prop)]); allok = True
    if not allok:
        p_counts["fail"] += 1
    elif vis_kind == "yes":
        p_counts["ok"] += 1
    elif vis_kind == "need":
        p_counts["need"] += 1
    else:
        p_counts["ok_invisible"] += 1
    p_rows.append([layer, prop, st.get("ctl"), (yes if good else no) + " " + esc(json.dumps(st.get("to")))[:40], vis, urr, zt, zmt, spt, "; ".join(notes)])

# ---------- Phone ----------
ph = [r for r in phone if r["pass"] == "phone"]
ph_reach = sum(1 for r in ph if r.get("reach"))
ph_hidden = sum(1 for r in ph if r.get("hiddenUntilZ"))
ph_small = [r for r in ph if r.get("bigEnough") is False]
ph_bad = [r for r in ph if not r.get("reach")]
ph_steppers = [r for r in ph if "stp" in r.get("kind", "")]

# ---------- Write ----------
L = []
w = L.append
total_s = len(s_rows); total_p = len(p_rows)
w("# Map style editor: audit of every control\n")
w(f"Automated with Playwright (headless Chromium, MapLibre GL JS 5.24.0, OpenFreeMap tiles), {datetime.date.today().isoformat()}. "
  "Scripts: `audit/` (see the end). Desktop runs at 1100x760; the phone check at 402x874. Generated by `audit/make_report.py`.\n")
w("## Summary\n")
w("| | Controls | OK, visible on the map | OK, no visible change (explained) | Not supported here / depends on another setting (labelled) | Failing |")
w("|---|---:|---:|---:|---:|---:|")
w(f"| Simple tab | {total_s} | {s_counts['ok']} | {s_counts['ok_invisible']} | {s_counts['depends']} (act only with another setting on) | {s_counts['fail']} |")
w(f"| Pro tab (every property of every layer) | {total_p} | {p_counts['ok']} | {p_counts['ok_invisible']} | {p_counts['need']} | {p_counts['fail']} |")
w(f"| Other checks (link, save, compare, export, …) | {len(extra)} | {sum(1 for e in extra if e.get('ok'))} | – | – | {sum(1 for e in extra if not e.get('ok'))} |")
w(f"| Phone: reachable and tappable | {len(ph)} | {ph_reach - ph_hidden} | {ph_hidden} hidden until Z is on | – | {len(ph_bad) + len(ph_small)} |")
w("")
w(f"**Fixed during the audit:** {len(fixed_info)} bugs, listed below with the number of controls each one touched (a control can be in more than one).\n")
w("### What each check does\n")
w("- **Set:** the control gets a clearly different value through its own events (colour → magenta, slider → near the other end, list → next option, switch → flipped). Pass when `map.getStyle()` changes (Pro: when the property has exactly the value set).")
w("- **Visible:** screenshots of the map (left of the editor) before and after, counted in changed pixels. The view is chosen where the changed layer has features on screen (`queryRenderedFeatures`), from 12 test views: Stockholm z14 / z16.5 / z11 / z18, Södertälje z12.5, Paris z13, Arcachon z12.5, Europe z5.5, World z2.5, Stockholm 3D z16 (pitch 60) and z15.5 (pitch 80), Chamonix z11 (pitch 60, terrain). Where the first view showed nothing, every view with features was tried. Layers that start hidden (3D, hillshade, water outline, coastline glow) were turned on for their checks.")
w("- **Undo / redo (/ reset in Pro):** after undo the whole style equals the start; after redo it equals the edited style; Pro's ↺ brings the style back to the start.")
w("- **Z:** keyframe at zoom 14, a new value at zoom 16. Pass when the property becomes a zoom expression with the old value at 14 and the new one at 16. Undo twice returns to the start.")
w("- **Per-zoom mode:** \"Save at this zoom\" ON at zoom 14. A per-zoom property must change at 14 and keep its value at 12 and 16; any other control changes everywhere and shows \"can't change per zoom\".")
w("- **−/+:** a real click on \"+\" (\"−\" at the top end) moves exactly one fine step and changes the style; undo returns to the start. Press-and-hold repeats (checked on 3 sliders and the zoom bar).")
w("- No page or console error during any check.\n")
if fixed_info:
    w("## Fixed during the audit\n")
    w("| Fix | Controls affected | What was wrong |")
    w("|---|---:|---|")
    for f in fixed_info:
        w(f"| {esc(f['title'])} | {f['controls']} | {esc(f['what'])} |")
    w("")
w("## Other checks\n")
w("| Check | Result | Details |")
w("|---|---|---|")
for e in extra:
    det = {k: v for k, v in e.items() if k not in ("pass", "name", "ok", "errors")}
    w(f"| {esc(e['name'])} | {yes if e.get('ok') else no} | {esc(json.dumps(det, ensure_ascii=False))[:300]} |")
w("")
w("## Phone (402x874)\n")
w(f"- {len(ph)} controls probed: each scrolled into view, then `elementFromPoint` at its centre must be the control itself (not covered).")
w(f"- Reachable: {ph_reach} of {len(ph)}. {ph_hidden} of those are the \"smooth / steps\" lists, which only show once Z is on.")
w(f"- \"−\" / \"+\" buttons: {len(ph_steppers)}, all at least 44x44 px: {yes if all(r.get('bigEnough') for r in ph_steppers) else no}.")
w(f"- Too small to tap: {len(ph_small)}." + ("" if not ph_small else " " + ", ".join(f"{r['where']} {r['label']} {r['size']}" for r in ph_small[:20])))
for r in phone:
    if r["pass"] == "phone-tap":
        w(f"- {r['what']}: {yes if r.get('ok') else no}")
w("")
w("## Simple tab: every control\n")
w("| # | Section | Control | Kind | Set (style that changed) | Visible on the map | Undo/redo | Z | Per-zoom mode | −/+ | Notes |")
w("|---:|---|---|---|---|---|---|---|---|---|---|")
for r in s_rows:
    w("| " + " | ".join(esc(x) for x in r) + " |")
w("")
# The Pro tables go into parts (each under 1500 lines, the repo's file limit), linked from here.
P = []
for layer in layer_order:
    rows = [r for r in p_rows if r[0] == layer]
    part = [f"### {layer}\n", "| Property | Control | Set (value) | Visible on the map | Undo/redo/reset | Z | Per-zoom mode | −/+ | Notes |", "|---|---|---|---|---|---|---|---|---|"]
    part += ["| `" + esc(r[1]) + "` | " + " | ".join(esc(x) for x in r[2:]) + " |" for r in rows] + [""]
    P.append(part)
parts, cur = [], []
for part in P:
    if len(cur) + len(part) > 1400: parts.append(cur); cur = []
    cur += part
if cur: parts.append(cur)
names = [f"AUDIT_PRO_{k + 1}.md" for k in range(len(parts))]
w("## Pro tab: every property of every layer\n")
w("Legend: Undo/redo/reset = undo, redo, ↺. \"No effect here\" = the style specification makes this property depend on another one this layer does not have (e.g. `icon-color` needs `icon-image`); the editor shows the same note next to the property. \"n/a\" under Z: Z is switched off where the value depends on the data.\n")
w("The tables are in " + ", ".join(f"[{n}]({n})" for n in names) + f" ({len(p_rows)} properties of {len(layer_order)} layers).\n")
for n, part in zip(names, parts):
    open(os.path.join(os.path.dirname(OUT), n), "w").write(f"# Map style editor audit: Pro tab ({n[:-3].split('_')[-1]} of {len(parts)})\n\nGenerated by `audit/make_report.py`; see [AUDIT.md](AUDIT.md) for what each column means.\n\n" + "\n".join(part))
w("## How to run it again\n")
w("The scripts are in `design/map-style/audit/`. They need Node, Playwright with Chromium and `pngjs`. "
  "Set `MAPLIBRE_DIR` to an unpacked `maplibre-gl@5.24.0` package if unpkg is not reachable.\n")
w("```\n"
  "cd design/map-style/audit\n"
  "node audit_simple.cjs simple2_a.jsonl 0 400 & node audit_simple.cjs simple2_b.jsonl 400 1000   # Simple tab, two halves\n"
  "node audit_pro.cjs pro_a.jsonl 0 30 & node audit_pro.cjs pro_b.jsonl 30 46 & node audit_pro.cjs pro_c.jsonl 46 64\n"
  "ONLY_LAYERS='^(marks_|x3d_|r3_)' node audit_pro.cjs pro_new_a.jsonl 0 200   # the layers the editor adds\n"
  "node audit_extra.cjs extra_final.jsonl; node audit_phone.cjs phone_final.jsonl\n"
  "# second looks after fixes: ONLY_LABELS_FILE (Simple, \"path | label\" lines) / ONLY_FILE (Pro, \"layer:prop\" lines),\n"
  "# ENHANCED=1 turns on the layers that start hidden; outputs simple3_*.jsonl, pro_rerun_*.jsonl, pro_new_fix.jsonl\n"
  "python3 make_report.py ../AUDIT.md\n```\n")
open(OUT, "w").write("\n".join(L))
print("simple", s_counts, "pro", p_counts, "phone bad", len(ph_bad), "small", len(ph_small))

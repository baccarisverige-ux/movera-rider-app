// Movera map style editor: shared slider controls.
// Every slider gets "−" and "+" buttons for fine steps (press and hold repeats)
// and, where the caller wants one, an exact value box.
"use strict";

(function () {
  const HOLD_DELAY = 400, HOLD_EVERY = 70;
  const decimals = (n) => (String(n).split(".")[1] || "").length;

  // One fine step on `range`: snap to the step grid, clamp, then fire input + change
  // so the slider's own handlers do the work (undo, per zoom, …).
  function nudge(range, fine, sign) {
    const min = +range.min, max = +range.max;
    const d = Math.max(decimals(fine), decimals(range.step === "any" ? 0 : range.step));
    let v = Math.round((+range.value + sign * fine) / fine) * fine;
    v = +Math.max(min, Math.min(max, v)).toFixed(d);
    if (v === +range.value) return false;
    range.value = v;
    range.dispatchEvent(new Event("input", { bubbles: true }));
    range.dispatchEvent(new Event("change", { bubbles: true }));
    return true;
  }

  function button(range, fine, sign, label) {
    const b = document.createElement("button");
    b.type = "button"; b.className = "stp"; b.textContent = sign < 0 ? "−" : "+";
    b.setAttribute("aria-label", `${label}: ${sign < 0 ? "less" : "more"} (${fine})`);
    b.title = `${sign < 0 ? "−" : "+"}${fine} (hold to repeat)`;
    let wait = null, rep = null;
    const stop = () => { clearTimeout(wait); clearInterval(rep); wait = rep = null; };
    b.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      stop();
      nudge(range, fine, sign);
      wait = setTimeout(() => { rep = setInterval(() => { if (!nudge(range, fine, sign)) stop(); }, HOLD_EVERY); }, HOLD_DELAY);
    });
    for (const ev of ["pointerup", "pointerleave", "pointercancel", "blur"]) b.addEventListener(ev, stop);
    // Keyboard (Enter / Space) gives a click with detail 0; pointer clicks were handled above.
    b.addEventListener("click", (e) => { if (e.detail === 0) nudge(range, fine, sign); });
    b.addEventListener("contextmenu", (e) => e.preventDefault());
    return b;
  }

  // Wrap `range` as [−] [slider] [+]. `fine` defaults to the slider's own step.
  function stepper(range, opts = {}) {
    const fine = +(opts.fine || range.dataset.fine || (range.step === "any" ? 1 : range.step) || 1);
    const label = opts.label || range.getAttribute("aria-label") || "Value";
    const wrap = document.createElement("span");
    wrap.className = "stepper";
    wrap.append(button(range, fine, -1, label), range, button(range, fine, +1, label));
    return wrap;
  }

  // A number box that mirrors `range` exactly and writes back on change.
  function exactBox(range, label) {
    const n = document.createElement("input");
    n.type = "number"; n.className = "exact"; n.step = range.step; n.min = range.min; n.max = range.max;
    n.setAttribute("aria-label", `${label} (exact value)`);
    n.addEventListener("change", () => {
      if (n.value === "") return;
      range.value = Math.max(+range.min, Math.min(+range.max, +n.value));
      range.dispatchEvent(new Event("input", { bubbles: true }));
      range.dispatchEvent(new Event("change", { bubbles: true }));
    });
    const show = () => { if (document.activeElement !== n) n.value = +(+range.value).toFixed(Math.max(decimals(range.step), 0) + 1); };
    range.addEventListener("input", show);
    n.sync = show;
    return n;
  }

  // Just the two buttons, for a slider that must stay where it is (the zoom bar and its keyframe dots).
  function buttons(range, fine, label) { return [button(range, fine, -1, label), button(range, fine, +1, label)]; }

  window.MoveraControls = { stepper, exactBox, nudge, buttons };
})();

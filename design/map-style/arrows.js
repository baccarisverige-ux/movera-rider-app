// Movera map style editor: direction arrow shapes (one-way streets, motorways) and
// "upload my own arrow". Every shape points right (along the line) and is drawn in a
// 32 x 32 box; the editor turns it into an SDF icon, so its colour can be set.
"use strict";

(function () {
  const poly = (g, pts) => { g.beginPath(); g.moveTo(...pts[0]); for (const p of pts.slice(1)) g.lineTo(...p); g.closePath(); g.fill(); };
  const stroke = (g, w, cap, paths) => {
    g.lineWidth = w; g.lineCap = cap; g.lineJoin = cap === "round" ? "round" : "miter"; g.strokeStyle = "#000";
    for (const pts of paths) { g.beginPath(); g.moveTo(...pts[0]); for (const p of pts.slice(1)) g.lineTo(...p); g.stroke(); }
  };
  const SHAPES = {
    chevron: { name: "Chevron", draw: (g) => poly(g, [[5, 3], [26, 16], [5, 29], [5, 20], [12, 16], [5, 12]]) },
    "chevron-thin": { name: "Thin chevron", draw: (g) => poly(g, [[8, 4], [25, 16], [8, 28], [8, 23], [18, 16], [8, 9]]) },
    "chevron-double": { name: "Double chevron", draw: (g) => {
      poly(g, [[2, 5], [15, 16], [2, 27], [2, 22], [9, 16], [2, 10]]);
      poly(g, [[14, 5], [27, 16], [14, 27], [14, 22], [21, 16], [14, 10]]);
    } },
    triangle: { name: "Triangle", draw: (g) => poly(g, [[7, 5], [27, 16], [7, 27]]) },
    "arrow-solid": { name: "Solid arrow", draw: (g) => { g.fillRect(3, 12, 16, 8); poly(g, [[16, 5], [29, 16], [16, 27]]); } },
    "arrow-line": { name: "Line arrow", draw: (g) => stroke(g, 3, "butt", [[[3, 16], [26, 16]], [[17, 7], [27, 16], [17, 25]]]) },
    "arrow-round": { name: "Rounded arrow", draw: (g) => stroke(g, 5, "round", [[[5, 16], [24, 16]], [[16, 8], [25, 16], [16, 24]]]) },
    dot: { name: "Dot", draw: (g) => { g.beginPath(); g.arc(16, 16, 6, 0, Math.PI * 2); g.fill(); } },
  };

  // A PNG / SVG file → a 32 x 32 mask as a small PNG data URL (black = the arrow).
  // Transparent images use their alpha; opaque ones their dark pixels.
  function fromFile(file) {
    return new Promise((resolve, reject) => {
      const url = URL.createObjectURL(file);
      const img = new Image();
      img.onload = () => {
        const S = 32, c = document.createElement("canvas"); c.width = c.height = S;
        const g = c.getContext("2d");
        const k = Math.min(S / img.width, S / img.height) * 0.9;
        const w = img.width * k, h = img.height * k;
        g.drawImage(img, (S - w) / 2, (S - h) / 2, w, h);
        URL.revokeObjectURL(url);
        const d = g.getImageData(0, 0, S, S);
        let transparent = false;
        for (let i = 3; i < d.data.length; i += 4) if (d.data[i] < 250) { transparent = true; break; }
        for (let i = 0; i < d.data.length; i += 4) {
          const lum = 0.299 * d.data[i] + 0.587 * d.data[i + 1] + 0.114 * d.data[i + 2];
          const on = transparent ? d.data[i + 3] > 127 : lum < 128;
          d.data[i] = d.data[i + 1] = d.data[i + 2] = 0; d.data[i + 3] = on ? 255 : 0;
        }
        g.putImageData(d, 0, 0);
        resolve(c.toDataURL("image/png"));
      };
      img.onerror = () => { URL.revokeObjectURL(url); reject(new Error("not an image")); };
      img.src = url;
    });
  }
  // A mask data URL → a draw function for the SDF maker (async: the image must load first).
  function maskDraw(dataUrl) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => resolve((g) => g.drawImage(img, 0, 0, 32, 32));
      img.onerror = reject;
      img.src = dataUrl;
    });
  }
  window.MoveraArrows = { SHAPES, fromFile, maskDraw, LINK_LIMIT: 6000 };
})();

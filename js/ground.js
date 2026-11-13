// Рисунок земли — вариант «реалистичный» (выбран пользователем из трёх превью: реалистичный, гравюра, плакатный).
// Только картинка: физика берега — Entities.groundPoints, не меняется.
// Земля запекается один раз на бой в offscreen-канвас (ключ — уровень, масштаб, вид берега, сцена):
// фактура из шума в пониженном разрешении (глубина — от нарисованной кромки, карта расстояний),
// неровная кромка, трава, камни — вектором в полном. Вода рисуется под маской земли (clipOutsideGround).

const GroundArt = {
  cache: null,

  // ---------- общее ----------
  seedOf(id) { let s = 0; for (const ch of id) s = Math.imul(s, 31) + ch.charCodeAt(0) | 0; return s & 0xffff; },
  n(x, y, seed) { return Render.vnoise(x, y, 1 << 20, seed); },
  f(x, y, seed, oct = 4) { return Render.fbm(x, y, 1 << 20, seed, oct); },
  clamp(v, a, b) { return v < a ? a : v > b ? b : v; },
  mix(p, q, k) { return [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k, p[2] + (q[2] - p[2]) * k]; },
  hex(c) { return `rgb(${c[0] | 0},${c[1] | 0},${c[2] | 0})`; },

  // Ячеистый шум: расстояние до ближайшей и второй точки, id ячейки (глыбы, камни)
  cell(x, y, seed) {
    const ix = Math.floor(x), iy = Math.floor(y);
    let d1 = 9, d2 = 9, id = 0;
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
      const cx = ix + i, cy = iy + j;
      const px = cx + Render.hash2(cx, cy, seed), py = cy + Render.hash2(cx, cy, seed + 1);
      const d = Math.hypot(x - px, y - py);
      if (d < d1) { d2 = d1; d1 = d; id = Render.hash2(cx, cy, seed + 2); } else if (d < d2) d2 = d;
    }
    return { d1, d2, id };
  },

  // Профиль, наклон и «глубина» точки под поверхностью (по нормали, приближённо)
  slopeAt(pts, x) {
    for (let i = 1; i < pts.length; i++) if (x <= pts[i].x && pts[i].x > pts[i - 1].x) return (pts[i].y - pts[i - 1].y) / (pts[i].x - pts[i - 1].x);
    return 0;
  },

  // Контур поверхности с неровностью по нормали; на пологих участках — почти ровный (там стоит кладка)
  outline(pts, seed) {
    const out = [];
    let arc = 0;
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1], b = pts[i], L = Math.hypot(b.x - a.x, b.y - a.y);
      if (L < 1e-6) continue;
      const tx = (b.x - a.x) / L, ty = (b.y - a.y) / L, nx = -ty, ny = tx; // нормаль наружу (вверх-вправо)
      const steep = Math.abs(ty); // 0 — ровно, 1 — отвесно
      const N = Math.max(1, Math.ceil(L / 0.06));
      for (let k = (i === 1 ? 0 : 1); k <= N; k++) {
        const t = k / N, s = arc + L * t;
        const amp = 0.04 + 0.22 * steep * steep;
        const off = amp * ((this.f(s * 0.9, 3.3, seed + 5, 4) - 0.5) * 2.2 + (this.n(s * 6, 7.1, seed + 9) - 0.5) * 0.5);
        // у концов отрезков и на краях кадра — без смещения по нормали вниз (чтобы пушка и кладка стояли)
        const o = steep < 0.15 ? Math.max(0, off) * 0.3 : off;
        out.push({ x: a.x + (b.x - a.x) * t + nx * o, y: a.y + (b.y - a.y) * t + ny * o, steep, s, nx, ny });
      }
      arc += L;
    }
    return out;
  },

  // Расстояние (в пикселях фактуры) от каждой точки суши до кромки: маска контура + двухпроходная фаска (chamfer).
  // Края кадра слева и снизу кромкой не считаются — контур маски выходит за них.
  depthField(line, B, PPM, tw, th) {
    const mc = document.createElement('canvas'); mc.width = tw; mc.height = th;
    const m = mc.getContext('2d'), X = x => (x - B.x0) * PPM, Y = y => (B.y1 - y) * PPM;
    m.beginPath();
    m.moveTo(X(B.x0 - 2), Y(B.y0 - 2));
    m.lineTo(X(B.x0 - 2), Y(line[0].y));
    for (const p of line) m.lineTo(X(p.x), Y(p.y));
    m.lineTo(X(B.x1 + 2), Y(line[line.length - 1].y));
    m.lineTo(X(B.x1 + 2), Y(B.y0 - 2));
    m.closePath();
    m.fillStyle = '#fff'; m.fill();
    const A = m.getImageData(0, 0, tw, th).data, d = new Float32Array(tw * th), INF = 1e9, R2 = Math.SQRT2;
    for (let i = 0; i < tw * th; i++) d[i] = A[i * 4 + 3] > 127 ? INF : 0;
    for (let y = 0; y < th; y++) for (let x = 0; x < tw; x++) {
      const i = y * tw + x; if (!d[i]) continue;
      let v = d[i];
      if (x > 0) v = Math.min(v, d[i - 1] + 1);
      if (y > 0) { v = Math.min(v, d[i - tw] + 1); if (x > 0) v = Math.min(v, d[i - tw - 1] + R2); if (x < tw - 1) v = Math.min(v, d[i - tw + 1] + R2); }
      d[i] = v;
    }
    for (let y = th - 1; y >= 0; y--) for (let x = tw - 1; x >= 0; x--) {
      const i = y * tw + x; if (!d[i]) continue;
      let v = d[i];
      if (x < tw - 1) v = Math.min(v, d[i + 1] + 1);
      if (y < th - 1) { v = Math.min(v, d[i + tw] + 1); if (x < tw - 1) v = Math.min(v, d[i + tw + 1] + R2); if (x > 0) v = Math.min(v, d[i + tw - 1] + R2); }
      d[i] = v;
    }
    for (let i = 0; i < tw * th; i++) if (d[i] >= INF) d[i] = 40 * PPM; // глубоко внутри (не дошло ни от одной кромки)
    return { d, tw, th, PPM, B };
  },

  bounds(pts) {
    const W = CFG.world, bottom = W.bottom - 0.5;
    let x1 = -1;
    for (const p of pts) if (p.y > W.bottom - 0.2) x1 = Math.max(x1, p.x);
    x1 = Math.min(W.width + 1, Math.max(x1, 6) + 1.5);
    let top = bottom;
    for (const p of pts) if (p.x < x1) top = Math.max(top, p.y);
    return { x0: -1.2, x1, y0: bottom, y1: top + 1.2 };
  },

  // ---------- запекание ----------
  build(id, kind) {
    const pts = Entities.groundPoints(), seed = this.seedOf(id), B = this.bounds(pts);
    const s = Render.s, Wd = Math.ceil((B.x1 - B.x0) * s), Hd = Math.ceil((B.y1 - B.y0) * s);
    const cv = document.createElement('canvas'); cv.width = Wd; cv.height = Hd;
    const g = cv.getContext('2d');
    const X = x => (x - B.x0) * s, Y = y => (B.y1 - y) * s;
    const line = this.outline(pts, seed);
    const path = () => {
      g.beginPath();
      g.moveTo(X(B.x0), Y(B.y0));
      g.lineTo(X(B.x0), Y(line[0].y));
      for (const p of line) if (p.x >= B.x0 - 0.5 && p.x <= B.x1 + 0.5) g.lineTo(X(p.x), Y(p.y));
      g.lineTo(X(B.x1), Y(B.y0));
      g.closePath();
    };
    // Фактура — в пониженном разрешении
    const PPM = Math.min(s, 22);
    const tw = Math.ceil((B.x1 - B.x0) * PPM), th = Math.ceil((B.y1 - B.y0) * PPM);
    const tc = document.createElement('canvas'); tc.width = tw; tc.height = th;
    const tg = tc.getContext('2d'), im = tg.createImageData(tw, th), D = im.data;
    // Глубина под нарисованной кромкой (а не под физической линией): карта расстояний по маске контура
    const field = this.depthField(line, B, PPM, tw, th);
    const ctx = { kind, seed, pts, water: CFG.water.level };
    for (let py = 0; py < th; py++) {
      const y = B.y1 - (py + 0.5) / PPM;
      for (let px = 0; px < tw; px++) {
        const x = B.x0 + (px + 0.5) / PPM;
        const sl = this.slopeAt(pts, x);
        const c = this.pixel(x, y, field.d[py * tw + px] / PPM, sl, ctx);
        const k = (py * tw + px) * 4; D[k] = c[0]; D[k + 1] = c[1]; D[k + 2] = c[2]; D[k + 3] = 255;
      }
    }
    tg.putImageData(im, 0, 0);
    g.save();
    path(); g.clip();
    g.imageSmoothingQuality = 'high';
    g.drawImage(tc, 0, 0, Wd, Hd);
    g.restore();
    this.detail(g, { X, Y, s, line, pts, kind, seed, B, path });
    return { img: cv, B, line };
  },

  draw() { // земля боя (или меню)
    const id = (Game.active && Game.level && Game.level.id) || 'menu';
    const kind = CFG.shore.kind || 'sand';
    const key = [id, Render.s, kind, CFG.scene].join('|');
    if (!this.cache || this.cache.key !== key) {
      const t0 = performance.now();
      this.cache = Object.assign(this.build(id, kind), { key });
      this.cache.ms = Math.round(performance.now() - t0);
    }
    const { img, B } = this.cache;
    Render.ctx.drawImage(img, Render.X(B.x0), Render.Y(B.y1));
  },

  // Вода рисуется по маске земли: всё, кроме земли, сдвинутой внутрь на inset px. Вода заходит под край
  // земли, поэтому на стыке нет щелей (ни от неровной кромки, ни от сглаживания двух краёв).
  clipOutsideGround(ctx, inset = 1.5) {
    if (!this.cache) return false;
    const { line, B } = this.cache, k = inset / Render.s, X = x => Render.X(x), Y = y => Render.Y(y);
    const p = new Path2D();
    p.rect(0, 0, Render.canvas.width, Render.canvas.height);
    p.moveTo(X(B.x0 - 1), Y(B.y0 - 1));
    p.lineTo(X(B.x0 - 1), Y(line[0].y - line[0].ny * k));
    for (const q of line) p.lineTo(X(q.x - q.nx * k), Y(q.y - q.ny * k));
    p.lineTo(X(B.x1 + 1), Y(line[line.length - 1].y - k));
    p.lineTo(X(B.x1 + 1), Y(B.y0 - 1));
    p.closePath();
    ctx.clip(p, 'evenodd');
    return true;
  },

  // Дальний берег: сопки в три плана, бледнеют вдаль; лес по ближнему
  drawFarShore() {
    const ctx = Render.ctx, lv = CFG.water.level, fog = CFG.weather.fog || 0;
    const id = (Game.active && Game.level && Game.level.id) || 'menu', seed = this.seedOf(id);
    const planes = [{ c: '#b9cbd6', h: 4.2, x0: 16, f: 0.09 }, { c: '#9bb2bf', h: 2.4, x0: 15, f: 0.16 }, { c: '#7f97a3', h: 1.1, x0: 14, f: 0.3 }];
    planes.forEach((P, i) => {
      ctx.beginPath();
      ctx.moveTo(Render.X(P.x0), Render.Y(lv));
      for (let x = P.x0; x <= 50; x += 0.25) {
        const rise = Math.min(1, (x - P.x0) / 5);
        let h = P.h * (0.35 + 0.65 * this.f(x * P.f, i * 3.1, seed + 40 + i, 4));
        if (i === 0) h += 2.6 * Math.max(0, 1 - Math.abs(x - 33) / 6) ** 1.6; // дальняя сопка конусом
        ctx.lineTo(Render.X(x), Render.Y(lv + rise * h));
      }
      ctx.lineTo(Render.X(50), Render.Y(lv));
      ctx.closePath();
      ctx.globalAlpha = 1 - fog * (0.6 - i * 0.15);
      ctx.fillStyle = P.c; ctx.fill();
      if (i === 2) { // лес по ближнему плану
        ctx.fillStyle = 'rgba(70,95,85,0.45)';
        for (let x = 15; x < 50; x += 0.35) {
          const h = P.h * (0.35 + 0.65 * this.f(x * P.f, i * 3.1, seed + 42, 4)) * Math.min(1, (x - P.x0) / 5);
          if (this.n(x * 0.4, 1, seed + 77) > 0.45) { ctx.beginPath(); ctx.arc(Render.X(x), Render.Y(lv + h - 0.05), 0.22 * Render.s, Math.PI, 0); ctx.fill(); }
        }
      }
      ctx.globalAlpha = 1;
    });
  },

  // ---------- палитры по виду берега ----------
  pal: {
    sand:  { a: [206, 182, 128], b: [176, 150, 98],  dark: [120, 98, 66],  grass: [104, 140, 66], grassD: [62, 92, 42] },
    rock:  { a: [150, 144, 132], b: [112, 106, 98],  dark: [64, 60, 56],   grass: [96, 128, 64],  grassD: [56, 82, 40] },
    cliff: { a: [184, 124, 80],  b: [150, 96, 60],   dark: [92, 56, 34],   grass: [98, 134, 60],  grassD: [58, 86, 38] },
    grass: { a: [140, 118, 82],  b: [108, 88, 60],   dark: [66, 52, 36],   grass: [92, 140, 58],  grassD: [52, 90, 36] },
  },

  // ---------- фактура и детали ----------
  pixel(x, y, d, sl, C) {
    const P = this.pal[C.kind] || this.pal.sand, sd = C.seed;
    const big = this.f(x * 0.35, y * 0.35, sd + 1, 4), fine = this.n(x * 14, y * 14, sd + 2);
    let c;
    if (C.kind === 'rock') {
      // пласты: горизонтальные слои с наклоном, рваные вертикальные трещины, грань слоя сверху светлее
      const yy = y + x * 0.12 + (big - 0.5) * 0.8, layer = Math.floor(yy * 1.6), fy = yy * 1.6 - layer;
      const lid = Render.hash2(layer, 0, sd + 3);
      const q = this.cell(x * 0.7 + lid * 9, yy * 1.6, sd + 4);
      const crackV = this.clamp((q.d2 - q.d1) / 0.12, 0, 1);
      c = this.mix(P.b, P.a, 0.25 + 0.55 * lid + 0.25 * (q.id - 0.5) + 0.3 * (big - 0.5));
      c = this.mix(c, [235, 228, 210], 0.22 * this.clamp((fy - 0.82) / 0.12, 0, 1));
      c = this.mix(c, P.dark, 0.55 * this.clamp((0.1 - fy) / 0.1, 0, 1));
      c = this.mix(P.dark, c, 0.45 + 0.55 * crackV);
      c = this.mix(c, [96, 112, 80], 0.25 * this.clamp((this.f(x * 1.5, y * 1.5, sd + 12, 3) - 0.62) / 0.1, 0, 1)); // лишайник
    } else if (C.kind === 'cliff') {
      // глина: промоины — вертикальные потёки, пласты с прослойками
      const streak = this.f(x * 3.2, y * 0.25, sd + 4, 3);
      const band = 0.5 + 0.5 * Math.sin(y * 4.2 + big * 5);
      c = this.mix(P.b, P.a, 0.25 + 0.5 * band * 0.6 + 0.5 * (big - 0.5));
      c = this.mix(c, P.dark, this.clamp((0.42 - streak) * 2.2, 0, 0.5));
      const peb = this.cell(x * 4, y * 4, sd + 5);
      if (peb.d1 < 0.14 && peb.id > 0.7) c = this.mix([140, 128, 112], [180, 170, 152], peb.id);
    } else if (C.kind === 'sand') {
      // песок: зерно, косые слои, галька ближе к воде
      const band = 0.5 + 0.5 * Math.sin((y - x * 0.15) * 6 + big * 4);
      c = this.mix(P.b, P.a, 0.4 + 0.3 * band + 0.4 * (big - 0.5));
      c = this.mix(c, P.dark, 0.18 * (fine > 0.8 ? 1 : 0));
      const peb = this.cell(x * 6, y * 6, sd + 6);
      const nearW = this.clamp(1 - Math.abs(y - C.water) / 1.4, 0, 1);
      if (peb.d1 < 0.22 && peb.id > 0.85 - 0.4 * nearW) c = this.mix([120, 112, 100], [176, 168, 154], peb.id * (1 - peb.d1 * 3));
    } else {
      // задернованный склон: тёмная почва, корни, камни
      const band = 0.5 + 0.5 * Math.sin(y * 3 + big * 6);
      c = this.mix(P.b, P.a, 0.35 + 0.3 * band + 0.4 * (big - 0.5));
      const peb = this.cell(x * 2.2, y * 2.2, sd + 7);
      if (peb.d1 < 0.2 && peb.id > 0.82) c = this.mix([100, 98, 92], [150, 146, 136], 1 - peb.d1 * 4);
      const root = this.n(x * 9 + y * 3, y * 9, sd + 8);
      if (d < 0.6 && Math.abs(root - 0.5) < 0.025) c = this.mix(c, P.dark, 0.6);
    }
    // зерно
    c = this.mix(c, [0, 0, 0], (fine - 0.5) * 0.12);
    // почвенный слой под дёрном
    if (d < 0.35 && y > C.water + 0.3 && Math.abs(sl) < 2) c = this.mix(c, P.dark, 0.45 * (1 - d / 0.35) * (C.kind === 'rock' ? 0.5 : 1));
    // свет: кромка к солнцу светлее, вглубь темнее
    c = this.mix(c, [255, 246, 220], 0.16 * this.clamp(1 - d / 0.25, 0, 1) * (sl < -0.3 ? 1 : 0.4));
    c = this.mix(c, [20, 16, 12], this.clamp(d / 12, 0, 0.25));
    // мокрая полоса у воды и под водой
    const wet = this.clamp(1 - (y - C.water) / 0.5, 0, 1) * this.clamp(1 - d / 0.5, 0, 1);
    c = this.mix(c, this.mix(c, [40, 50, 48], 0.6), wet * 0.75);
    return c;
  },

  detail(g, A) {
    const { X, Y, s, line, kind, seed } = A, P = this.pal[kind] || this.pal.sand, lv = CFG.water.level;
    // тень под бровкой
    g.save(); A.path(); g.clip();
    g.strokeStyle = 'rgba(30,22,14,0.35)'; g.lineWidth = 0.08 * s;
    g.beginPath(); line.forEach((p, i) => i ? g.lineTo(X(p.x - p.nx * 0.05), Y(p.y - p.ny * 0.05)) : g.moveTo(X(p.x), Y(p.y))); g.stroke();
    g.restore();
    // трава: пучки по пологим участкам выше воды, на бровке свисает
    const grassy = p => p.y > lv + 0.45 && p.steep < (kind === 'rock' ? 0.55 : 0.75);
    g.lineCap = 'round';
    for (let i = 0; i < line.length; i++) {
      const p = line[i];
      if (!grassy(p)) continue;
      // дёрн
      g.fillStyle = this.hex(this.mix(P.grassD, P.grass, 0.5));
      g.beginPath(); g.arc(X(p.x), Y(p.y), 0.1 * s, 0, Math.PI * 2); g.fill();
      const edge = !grassy(line[Math.min(line.length - 1, i + 6)]);
      const blades = 3 + Math.floor(Render.hash2(i, 1, seed) * 4);
      for (let b = 0; b < blades; b++) {
        const r = Render.hash2(i, b + 3, seed), h = (0.1 + 0.28 * r * r) * (kind === 'sand' ? 1.3 : 1);
        const lean = -0.25 + (Render.hash2(i, b + 9, seed) - 0.5) * 0.7 + (edge ? 0.9 : 0);
        const x0 = p.x + (Render.hash2(i, b + 13, seed) - 0.5) * 0.06;
        g.strokeStyle = this.hex(this.mix(P.grassD, P.grass, Render.hash2(i, b + 17, seed) * 1.2));
        g.lineWidth = Math.max(1, 0.035 * s);
        g.beginPath(); g.moveTo(X(x0), Y(p.y - 0.02));
        const ty = edge ? p.y + h * 0.3 - h * 0.5 : p.y + h;
        g.quadraticCurveTo(X(x0 + lean * h * 0.3), Y(p.y + h * 0.7), X(x0 + lean * h), Y(ty));
        g.stroke();
      }
    }
    // камни у подножия и на пологом склоне у воды
    const n = 14;
    for (let k = 0; k < n; k++) {
      const p = line[Math.floor(Render.hash2(k, 31, seed) * line.length)];
      if (!p || p.y > lv + 1.2 || p.y < lv - 2) continue;
      const r = 0.06 + 0.12 * Render.hash2(k, 32, seed);
      const cx = X(p.x + p.nx * r * 0.4), cy = Y(p.y + p.ny * r * 0.4);
      const gr = g.createRadialGradient(cx + 0.3 * r * s, cy - 0.4 * r * s, 0, cx, cy, r * s * 1.2);
      gr.addColorStop(0, '#a9a69e'); gr.addColorStop(1, '#4e4b46');
      g.fillStyle = gr; g.beginPath(); g.ellipse(cx, cy, r * s * 1.3, r * s, 0, 0, Math.PI * 2); g.fill();
    }
  },
};

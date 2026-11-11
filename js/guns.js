// Рисунок пушек (набор «Крепостная батарея», выбран пользователем из трёх превью):
// игрок — длинная пушка на крепостном лафете с поворотной рамой, поддержка — бронзовый единорог
// на полевом лафете, корабли — короткие бомбические пушки на салазках.
// Только картинка: ось цапф и дуло стоят там же, где их считает физика (pivot, barrelLength).
//
// Рисует в своей системе: метры, ось Y вверх, цапфы в (0, 0), опора лафета на y = -H, ствол смотрит в +x.
// GunArt.draw(ctx, s, o) — см. описание полей у draw.
const GunArt = {
  PAL: {
    iron: '#2b2e33', ironBroken: '#57514a', bronze: '#8a6a35', fit: '#15171a', roller: '#3a3d42',
    woodFort: '#3f5b3d',  // свои лафеты — зелёные (не сверено с источниками)
    woodShip: '#8a3a26',  // салазки противника — красный сурик (иначе сливаются с бурым корпусом; окраска условная)
  },
  // Профили стволов: [доля длины от казны, радиус в долях R]
  PROF: {
    long: [[0,.9],[.01,1.04],[.035,1.04],[.04,.97],[.31,.93],[.315,.99],[.335,.99],[.34,.86],[.58,.82],[.585,.86],[.6,.86],[.605,.74],[.87,.64],[.88,.68],[.895,.68],[.9,.6],[.93,.6],[.96,.72],[.975,.77],[1,.77]],
    shell: [[0,.9],[.015,1.04],[.06,1.04],[.065,1],[.45,.95],[.455,.99],[.48,.99],[.485,.9],[.93,.8],[.94,.86],[1,.86]],
    licorne: [[0,.6],[.03,.66],[.12,.95],[.13,1.03],[.16,1.03],[.17,.97],[.38,.92],[.385,.98],[.41,.98],[.415,.86],[.84,.74],[.85,.8],[.87,.8],[.875,.7],[.93,.72],[.97,.86],[1,.86]],
  },
  RINGS: { long: [.02,.32,.59,.885,.97], shell: [.04,.47,.94], licorne: [.145,.4,.86,.97] },

  px: 0.02, // один экранный пиксель в метрах — для толщины линий

  // ---------- цвет ----------
  rgb(c) {
    if (c[0] === '#') { const n = parseInt(c.slice(1), 16); return [n >> 16, (n >> 8) & 255, n & 255]; }
    return c.match(/\d+/g).slice(0, 3).map(Number);
  },
  tone(c, k) { // k > 0 — светлее, k < 0 — темнее
    const f = v => Math.round(k >= 0 ? v + (255 - v) * k : v * (1 + k));
    const [r, g, b] = this.rgb(c);
    return `rgb(${f(r)},${f(g)},${f(b)})`;
  },

  // ---------- примитивы ----------
  poly(ctx, pts) { ctx.beginPath(); pts.forEach((p, i) => i ? ctx.lineTo(p[0], p[1]) : ctx.moveTo(p[0], p[1])); ctx.closePath(); },
  rect(x, y, w, h) { return ctx => { ctx.beginPath(); ctx.rect(x, y, w, h); }; },
  // Залить фигуру вертикальным градиентом (yTop > yBot) и обвести тонкой тенью
  fill(ctx, path, base, yTop, yBot) {
    path(ctx);
    const g = ctx.createLinearGradient(0, yTop, 0, yBot);
    g.addColorStop(0, this.tone(base, .28)); g.addColorStop(.45, base); g.addColorStop(1, this.tone(base, -.45));
    ctx.fillStyle = g; ctx.fill();
    ctx.strokeStyle = 'rgba(0,0,0,.4)'; ctx.lineWidth = .8 * this.px; ctx.stroke();
  },
  bolt(ctx, x, y, r) {
    if (r < this.px * .6) return;
    ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fillStyle = this.PAL.fit; ctx.fill();
    ctx.beginPath(); ctx.arc(x - r * .3, y + r * .3, r * .4, 0, Math.PI * 2); ctx.fillStyle = 'rgba(255,255,255,.35)'; ctx.fill();
  },
  grain(ctx, path, x0, x1, ys, base) {
    if (this.px > .04) return; // на мелком экране волокна не видны
    ctx.save(); path(ctx); ctx.clip();
    ctx.strokeStyle = this.tone(base, -.32); ctx.globalAlpha = .55; ctx.lineWidth = .8 * this.px; ctx.beginPath();
    for (const y of ys) { ctx.moveTo(x0, y); ctx.bezierCurveTo(x0 + (x1 - x0) * .3, y + .01, x0 + (x1 - x0) * .7, y - .012, x1, y); }
    ctx.stroke(); ctx.restore();
  },
  truck(ctx, x, y, r, wood) {
    ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2);
    const g = ctx.createRadialGradient(x - r * .3, y + r * .3, r * .1, x, y, r);
    g.addColorStop(0, this.tone(wood, .12)); g.addColorStop(1, this.tone(wood, -.4)); ctx.fillStyle = g; ctx.fill();
    ctx.lineWidth = Math.max(.12 * r, this.px); ctx.strokeStyle = this.tone(wood, -.5); ctx.stroke();
    this.bolt(ctx, x, y, r * .28);
  },
  spoked(ctx, x, y, r, wood) {
    const px = this.px;
    ctx.lineCap = 'butt';
    ctx.strokeStyle = this.tone(wood, -.1); ctx.lineWidth = Math.max(.07 * r, 1.2 * px);
    ctx.beginPath();
    for (let i = 0; i < 12; i++) { const a = i * Math.PI / 6 + .13; ctx.moveTo(x + Math.cos(a) * r * .18, y + Math.sin(a) * r * .18); ctx.lineTo(x + Math.cos(a) * r * .86, y + Math.sin(a) * r * .86); }
    ctx.stroke();
    ctx.beginPath(); ctx.arc(x, y, r * .9, 0, Math.PI * 2); ctx.lineWidth = Math.max(.14 * r, 1.5 * px); ctx.strokeStyle = this.tone(wood, .05); ctx.stroke();
    ctx.beginPath(); ctx.arc(x, y, r * .99, 0, Math.PI * 2); ctx.lineWidth = Math.max(.06 * r, 1.2 * px); ctx.strokeStyle = this.PAL.fit; ctx.stroke();
    ctx.beginPath(); ctx.arc(x, y, r * .2, 0, Math.PI * 2); ctx.fillStyle = this.tone(wood, -.15); ctx.fill();
    ctx.lineWidth = Math.max(.04 * r, px); ctx.stroke();
    this.bolt(ctx, x, y, r * .08);
  },

  // ---------- ствол ----------
  // b: { prof, fwd (дуло впереди цапф), back (казна позади цапф), D (наибольший диаметр), dolphin }
  barrel(ctx, b, color) {
    const P = this.PROF[b.prof], L = b.fwd + b.back, R = b.D / 2, X = u => -b.back + u * L, px = this.px;
    const outline = c => {
      c.beginPath();
      P.forEach(([u, r], i) => i ? c.lineTo(X(u), r * R) : c.moveTo(X(u), r * R));
      for (let i = P.length - 1; i >= 0; i--) c.lineTo(X(P[i][0]), -P[i][1] * R);
      c.closePath();
    };
    // винград (шишка на казне)
    ctx.beginPath(); ctx.rect(X(0) - .07 * L, -.26 * R, .075 * L, .52 * R);
    ctx.arc(X(0) - .085 * L, 0, .34 * R, 0, Math.PI * 2);
    ctx.fillStyle = this.tone(color, -.1); ctx.fill();
    // тело: блик сверху, тень снизу — литой металл
    outline(ctx);
    const g = ctx.createLinearGradient(0, R, 0, -R);
    g.addColorStop(0, this.tone(color, -.25)); g.addColorStop(.16, this.tone(color, .62)); g.addColorStop(.3, this.tone(color, .2));
    g.addColorStop(.62, color); g.addColorStop(.88, this.tone(color, -.55)); g.addColorStop(1, this.tone(color, -.2));
    ctx.fillStyle = g; ctx.fill();
    ctx.strokeStyle = 'rgba(0,0,0,.5)'; ctx.lineWidth = .8 * px; ctx.stroke();
    // кольца: блик у уступа и тень за ним
    if (R > 3 * px) {
      ctx.lineWidth = Math.max(.9 * px, .006);
      for (const u of this.RINGS[b.prof]) {
        ctx.beginPath(); ctx.moveTo(X(u), -R * .8); ctx.lineTo(X(u), R * .9); ctx.strokeStyle = 'rgba(255,255,255,.28)'; ctx.stroke();
        ctx.beginPath(); ctx.moveTo(X(u) + 1.4 * px, -R * .8); ctx.lineTo(X(u) + 1.4 * px, R * .9); ctx.strokeStyle = 'rgba(0,0,0,.35)'; ctx.stroke();
      }
    }
    // затравка и срез дула
    ctx.beginPath(); ctx.arc(X(.06), R * .9, Math.max(.03 * R, .7 * px), 0, Math.PI * 2); ctx.fillStyle = 'rgba(0,0,0,.6)'; ctx.fill();
    ctx.beginPath(); ctx.ellipse(X(1), 0, Math.max(.04 * R, px), R * .42, 0, 0, Math.PI * 2); ctx.fillStyle = '#0b0b0c'; ctx.fill();
    // дельфины единорога
    if (b.dolphin) {
      ctx.lineWidth = Math.max(.07 * R, 1.2 * px); ctx.lineCap = 'round'; ctx.strokeStyle = this.tone(color, .25);
      for (const u of [.24, .36]) { ctx.beginPath(); ctx.arc(X(u), R * .95, .19 * R, Math.PI * .1, Math.PI * .9); ctx.stroke(); }
    }
  },

  // цапфа под обоймой
  trunnion(ctx, H, color) {
    const r = .1 * H;
    ctx.beginPath(); ctx.arc(0, 0, .16 * H, Math.PI, 0, true);
    ctx.lineWidth = Math.max(.05 * H, 1.5 * this.px); ctx.strokeStyle = this.PAL.fit; ctx.stroke();
    this.bolt(ctx, -.2 * H, -.02 * H, .028 * H); this.bolt(ctx, .2 * H, -.02 * H, .028 * H);
    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2);
    const g = ctx.createRadialGradient(-r * .35, r * .35, r * .1, 0, 0, r);
    g.addColorStop(0, this.tone(color, .55)); g.addColorStop(1, this.tone(color, -.3));
    ctx.fillStyle = g; ctx.fill();
  },

  // ---------- лафеты: back — неподвижная часть (рама, салазки), front — откатывается со стволом, over — поверх ствола ----------
  CARRIAGE: {
    fortress: { // крепостной лафет на поворотной раме: рама лежит ровно на шкворневом брусе и заднем катке
      back(A, ctx, H, sx, wood) {
        const P = (a, b) => [a * H * sx, b * H];
        A.fill(ctx, A.rect(...P(-1.75, -1.0), 2.75 * H * sx, .06 * H), '#4a4743', -.94 * H, -H);
        A.fill(ctx, A.rect(...P(.5, -.94), .36 * H * sx, .22 * H), A.PAL.roller, -.72 * H, -.94 * H);
        const slide = c => A.poly(c, [P(.85, -.56), P(-1.62, -.56), P(-1.62, -.72), P(.85, -.72)]);
        A.fill(ctx, slide, A.tone(wood, -.12), -.56 * H, -.72 * H);
        A.grain(ctx, slide, -1.62 * H, .85 * H, [-.61 * H, -.67 * H], A.tone(wood, -.12));
        ctx.strokeStyle = A.PAL.fit; ctx.lineWidth = Math.max(.022 * H, A.px); ctx.beginPath();
        for (const a of [.6, -.1, -.9, -1.5]) { ctx.moveTo(...P(a, -.56)); ctx.lineTo(...P(a, -.72)); }
        ctx.stroke();
        A.spoked(ctx, -1.38 * H * sx, -.83 * H, .11 * H, A.tone(wood, -.2));
      },
      front(A, ctx, H, sx, wood) {
        const P = (a, b) => [a * H * sx, b * H], r = .14 * H;
        const cheek = c => {
          c.beginPath(); c.moveTo(...P(.48, -.5)); c.lineTo(...P(.48, -.08)); c.lineTo(r, 0);
          c.arc(0, 0, r, 0, Math.PI, true);
          c.lineTo(...P(-.3, -.03)); c.quadraticCurveTo(...P(-.8, -.04), ...P(-.88, -.44)); c.lineTo(...P(-.88, -.5));
          c.closePath();
        };
        A.fill(ctx, cheek, wood, 0, -.5 * H);
        A.grain(ctx, cheek, -H, .6 * H, [-.2 * H, -.36 * H], wood);
        ctx.strokeStyle = A.PAL.fit; ctx.lineWidth = Math.max(.035 * H, A.px);
        ctx.beginPath(); ctx.moveTo(...P(.48, -.47)); ctx.lineTo(...P(-.86, -.47)); ctx.stroke();
        for (const p of [[.36, -.36], [-.15, -.38], [-.55, -.34], [.36, -.15]]) A.bolt(ctx, ...P(...p), .026 * H);
        A.truck(ctx, .3 * H * sx, -.505 * H, .055 * H, A.PAL.roller);
        A.truck(ctx, -.68 * H * sx, -.505 * H, .055 * H, A.PAL.roller);
      },
    },
    field: { // полевой лафет единорога: хобот до опоры, большое колесо поверх ствола
      back() {},
      front(A, ctx, H, sx, wood) {
        const P = (a, b) => [a * H * sx, b * H], r = .14 * H;
        const trail = c => {
          c.beginPath(); c.moveTo(...P(.36, -.32)); c.lineTo(...P(.36, -.05)); c.lineTo(r, 0);
          c.arc(0, 0, r, 0, Math.PI, true);
          c.lineTo(...P(-.32, -.03)); c.lineTo(...P(-2.02, -.82)); c.lineTo(...P(-2.1, -1.0)); c.lineTo(...P(-1.86, -1.0)); c.lineTo(...P(-.5, -.42));
          c.closePath();
        };
        A.fill(ctx, trail, wood, 0, -H);
        A.grain(ctx, trail, -2.2 * H, .5 * H, [-.3 * H, -.6 * H], wood);
        ctx.strokeStyle = A.PAL.fit; ctx.lineWidth = Math.max(.04 * H, A.px);
        ctx.beginPath(); ctx.moveTo(...P(-1.86, -1.0)); ctx.lineTo(...P(-2.1, -1.0)); ctx.lineTo(...P(-2.04, -.86)); ctx.stroke();
        for (const p of [[-.8, -.36], [-1.3, -.6], [-1.7, -.78]]) A.bolt(ctx, ...P(...p), .035 * H);
      },
      over(A, ctx, H, sx, wood) { A.spoked(ctx, -.05 * H, -.15 * H, .85 * H, wood); },
    },
    slide: { // салазки бомбической пушки
      back(A, ctx, H, sx, wood) {
        const P = (a, b) => [a * H * sx, b * H];
        for (const [a, b] of [[.5, .78], [-1.48, -1.2]]) A.fill(ctx, A.rect(a * H * sx, -H, (b - a) * H * sx, .2 * H), A.tone(wood, -.2), -.8 * H, -H);
        const sl = A.rect(...P(-1.55, -.82), 2.4 * H * sx, .13 * H);
        A.fill(ctx, sl, A.tone(wood, -.08), -.69 * H, -.82 * H);
      },
      front(A, ctx, H, sx, wood) {
        const P = (a, b) => [a * H * sx, b * H], r = .14 * H;
        const cheek = c => {
          c.beginPath(); c.moveTo(...P(.42, -.69)); c.lineTo(...P(.42, -.06)); c.lineTo(r, 0);
          c.arc(0, 0, r, 0, Math.PI, true);
          [[-.32, 0], [-.32, -.22], [-.66, -.26], [-.66, -.69]].forEach(p => c.lineTo(...P(...p)));
          c.closePath();
        };
        A.fill(ctx, cheek, wood, 0, -.69 * H);
        A.grain(ctx, cheek, -.7 * H * sx, .5 * H * sx, [-.25 * H, -.48 * H], wood);
        ctx.strokeStyle = A.PAL.fit; ctx.lineWidth = Math.max(.05 * H, 1.2 * A.px); ctx.lineCap = 'round';
        ctx.beginPath(); ctx.moveTo(...P(-.5, -.5)); ctx.lineTo(...P(-.85, -.88)); ctx.stroke();
        for (const p of [[.28, -.5], [-.3, -.55], [.28, -.2]]) A.bolt(ctx, ...P(...p), .03 * H);
      },
    },
  },

  // o: { sx, sy — экранная точка цапф; frame — угол опоры (корпуса/тела), рад; face — 1 (ствол вправо) или -1;
  //      H — высота цапф над опорой, м; carriage — 'fortress' | 'field' | 'slide'; stretch — растяжка лафета по x;
  //      barrel — профиль ствола; angle — мировой угол ствола, рад; recoil 0…1;
  //      iron, wood — цвета; broken: 'tilt' — ствол сбит на лафет, 'wreck' — обломки, ствол на палубе }
  draw(ctx, s, o) {
    const C = this.CARRIAGE[o.carriage], H = o.H, sx = o.stretch || 1, wood = o.wood;
    this.px = 1 / s;
    ctx.save();
    ctx.translate(o.sx, o.sy); ctx.scale(s, -s); ctx.rotate(o.frame); ctx.scale(o.face, 1);
    if (o.broken === 'wreck') {
      const wreck = c => this.poly(c, [[-.32 * H * sx, -H], [-.2 * H * sx, -.45 * H], [.05 * H, -.6 * H], [.28 * H * sx, -.3 * H], [.4 * H * sx, -H]]);
      C.back(this, ctx, H, sx, this.tone(wood, -.3));
      ctx.save(); ctx.translate(-.05, -.69 * H + o.barrel.D * .45); ctx.rotate(-.06); this.barrel(ctx, o.barrel, o.iron); ctx.restore();
      this.fill(ctx, wreck, this.tone(wood, -.35), -.3 * H, -H);
      ctx.restore(); return;
    }
    // угол ствола в системе лафета
    let rel = o.angle - o.frame;
    if (o.face < 0) rel = Math.PI - rel;
    rel = Math.atan2(Math.sin(rel), Math.cos(rel));
    const rec = o.broken ? 0 : o.recoil;
    C.back(this, ctx, H, sx, wood);
    ctx.save(); ctx.translate(-rec * .16, 0);           // лафет откатывается с рамы назад
    ctx.save();
    if (o.broken === 'tilt') { ctx.translate(0, -.15); ctx.rotate(-.25); } else ctx.rotate(rel);
    ctx.translate(-rec * .09, 0);                        // и ствол ещё немного — всего 0,25 м, как прежде
    this.barrel(ctx, o.barrel, o.iron);
    ctx.restore();
    C.front(this, ctx, H, sx, wood);
    this.trunnion(ctx, H, o.iron);
    if (C.over) C.over(this, ctx, H, sx, wood);
    ctx.restore();
    ctx.restore();
  },
};

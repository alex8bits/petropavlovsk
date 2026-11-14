// Флаги. Рисунок взят по эталонам с Викимедиа (Commons), чтобы не было отсебятины:
//  • Великобритания — «Flag of the United Kingdom (1-2).svg»: Юнион Джек образца 1801 г.
//    (действовал и в 1854 г.), пропорции 1:2, косой красный крест св. Патрика смещён.
//  • Россия — Андреевский флаг, «Naval Ensign of Russia.svg»: белое полотнище с синим косым
//    крестом из угла в угол, пропорции 2:3, ширина креста — 1/10 длины флага. Кормовой флаг
//    военного флота — на своих кораблях («Аврора», «Двина»).
//  • Россия — гюйс, «Naval Jack of Russia.svg»: красное полотнище, узкий белый прямой крест,
//    синий косой крест с белой каймой, пропорции 2:3. Он же крепостной флаг (1704–1913) —
//    над береговой батареей.
//  • Франция — «Flag of France (1794–1815, 1830–1958).svg»: триколор образца Второй империи,
//    вертикальные синяя, белая и красная полосы равной ширины, пропорции 2:3.
//  • США — флаг 31 звезды (1851–1858): 13 красно-белых полос, синий крыж высотой в 7 полос,
//    звёзды рядами 6-6-7-6-6, пропорции 10:19 (тогда не были узаконены). Под ним в бою идёт Virago.
// Каждый флаг один раз рисуется в отдельный холст, а в игре выводится полосками с волной.

const Flags = {
  images: {},

  init() {
    this.images.uk = this.make(1200, 600, ctx => {
      ctx.scale(20, 20); // единицы эталонного SVG: viewBox 0 0 60 30
      ctx.beginPath(); ctx.rect(0, 0, 60, 30); ctx.clip();
      ctx.fillStyle = '#012169'; ctx.fillRect(0, 0, 60, 30);
      const diag = new Path2D('M0,0 L60,30 M60,0 L0,30');
      const cross = new Path2D('M30,0 v30 M0,15 h60');
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 6; ctx.stroke(diag);
      ctx.save();
      ctx.clip(new Path2D('M30,15 h30 v15 z v15 h-30 z h-30 v-15 z v-15 h30 z'));
      ctx.strokeStyle = '#C8102E'; ctx.lineWidth = 4; ctx.stroke(diag);
      ctx.restore();
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 10; ctx.stroke(cross);
      ctx.strokeStyle = '#C8102E'; ctx.lineWidth = 6; ctx.stroke(cross);
    });
    this.images.andrew = this.make(900, 600, ctx => {
      ctx.scale(100, 100); // viewBox 0 0 9 6
      ctx.beginPath(); ctx.rect(0, 0, 9, 6); ctx.clip();
      ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, 9, 6);
      ctx.strokeStyle = '#0033a0'; ctx.lineWidth = 0.9;
      ctx.stroke(new Path2D('M0,0 L9,6 M9,0 L0,6'));
    });
    this.images.jack = this.make(900, 600, ctx => {
      ctx.scale(30, 30); // viewBox 0 0 30 20
      ctx.beginPath(); ctx.rect(0, 0, 30, 20); ctx.clip();
      ctx.fillStyle = '#D52B1E'; ctx.fillRect(0, 0, 30, 20);
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 1;
      ctx.stroke(new Path2D('M0,10 H30 M15,0 V20'));
      const diag = new Path2D('M0,0 L30,20 M0,20 L30,0');
      ctx.lineWidth = 4; ctx.stroke(diag);
      ctx.strokeStyle = '#0039A6'; ctx.lineWidth = 3; ctx.stroke(diag);
    });
    this.images.usa = this.make(1140, 600, ctx => {
      ctx.scale(6, 6); // 190 × 100 (10:19): 13 полос, крыж — 7 полос в высоту, 0,4 длины
      const st = 100 / 13;
      ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, 190, 100);
      ctx.fillStyle = '#B22234';
      for (let i = 0; i < 13; i += 2) ctx.fillRect(0, i * st, 190, st);
      const cw = 76, ch = 7 * st;
      ctx.fillStyle = '#3C3B6E'; ctx.fillRect(0, 0, cw, ch);
      ctx.fillStyle = '#fff';
      const rows = [6, 6, 7, 6, 6]; // 31 звезда (1851–1858)
      rows.forEach((n, r) => {
        const y = ch * (r + 0.5) / rows.length;
        for (let i = 0; i < n; i++) {
          const x = cw * (i + 0.5) / n, R = 2.6;
          ctx.beginPath();
          for (let k = 0; k < 10; k++) {
            const a = -Math.PI / 2 + k * Math.PI / 5, rr = k % 2 ? R * 0.382 : R;
            ctx.lineTo(x + rr * Math.cos(a), y + rr * Math.sin(a));
          }
          ctx.fill();
        }
      });
    });
    this.images.france =this.make(900, 600, ctx => {
      ctx.scale(100, 100); // viewBox 0 0 9 6
      ctx.fillStyle = '#002395'; ctx.fillRect(0, 0, 3, 6);
      ctx.fillStyle = '#fff'; ctx.fillRect(3, 0, 3, 6);
      ctx.fillStyle = '#ED2939'; ctx.fillRect(6, 0, 3, 6);
    });
  },

  make(w, h, paint) {
    const c = document.createElement('canvas');
    c.width = w; c.height = h;
    paint(c.getContext('2d'));
    return c;
  },

  // Флаг на ветру. (x, y) — верх древка/шкаторины в мировых координатах, angle — наклон древка
  // (0 — вертикально), w/h — размер в метрах. Полотнище развевается вправо (ветер с суши).
  draw(R, key, x, y, angle, w, h, phase = 0) {
    const img = this.images[key];
    if (!img) return;
    const ctx = R.ctx, s = R.s, t = Physics.time;
    const N = 16, sw = img.width / N;
    ctx.save();
    ctx.translate(R.X(x), R.Y(y));
    ctx.rotate(-angle);
    for (let i = 0; i < N; i++) {
      const u = i / N;
      // У древка полотнище почти неподвижно, к свободному краю волна сильнее
      const wave = Math.sin(u * 7 - t * 6 + phase) * h * 0.12 * u;
      const shade = 0.88 + 0.12 * Math.cos(u * 7 - t * 6 + phase);
      ctx.globalAlpha = 1;
      ctx.drawImage(img, i * sw, 0, sw + 1, img.height, u * w * s, wave * s, (w / N) * s + 1, h * s);
      // Лёгкая тень в складках
      ctx.globalAlpha = (1 - shade) * 1.5;
      ctx.fillStyle = '#000';
      ctx.fillRect(u * w * s, wave * s, (w / N) * s + 1, h * s);
    }
    ctx.restore();
  },
};

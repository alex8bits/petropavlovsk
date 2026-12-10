/// Частицы боя (только визуальные данные, без отрисовки). Перенос `Particles`
/// из `js/entities.js` 1:1; случайность — свой генератор `fx`, чтобы не трогать
/// генератор боя.
library;

import 'dart:math' as math;

import '../config/game_config.dart';
import '../physics/physics.dart';

/// Частица. Поля, которых у типа нет, — нули/null (как undefined в JS).
class Particle {
  /// `smoke`, `spark`, `drop`, `foam`, `dome`, `chip`, `splinter`, `bubble`,
  /// `flame`, `ember`, `pour`.
  String type;
  double x, y, vx, vy;
  double life, max, g, size, alpha;

  /// RGB (у щепы — дробные); null — цвет задаёт рисунок.
  List<double>? color;

  /// Задержка появления, с: пока > 0 — не движется, не стареет.
  double delay;

  // Дым: рост, постоянная роста, затухание скорости, подъём, непрозрачность.
  double age;
  double? grow, tau, drag, lift, peak;

  // Заготовки рисунка (дым, пламя, искра пожара; у пузыря ph задаёт вызывающий).
  double ph, f;
  int tex;

  bool fleck, wake;

  // Щепа и осколок: вращение, плавает ли, дрейф, уже ли на воде.
  bool float;
  double rot, spin, drift;
  bool wet;

  Particle({
    required this.type,
    required this.x,
    required this.y,
    this.vx = 0,
    this.vy = 0,
    this.life = 1,
    this.max = 1,
    this.g = -9.8,
    this.size = 0.1,
    this.alpha = 1,
    this.color,
    this.delay = 0,
    this.age = 0,
    this.grow,
    this.tau,
    this.drag,
    this.lift,
    this.peak,
    this.ph = 0,
    this.f = 0,
    this.tex = 0,
    this.fleck = false,
    this.wake = false,
    this.float = false,
    this.rot = 0,
    this.spin = 0,
    this.drift = 0,
    this.wet = false,
  });
}

/// Волновой пакет круга на воде.
class Ring {
  double x, amp, t0;
  Ring(this.x, this.amp, this.t0);
}

class Particles {
  Particles({
    required this.cfg,
    required this.physics,
    required this.fx,
    this.enabled = true,
  });

  final GameConfig cfg;
  final Physics physics;
  final math.Random fx;

  /// false — генераторы и update ничего не делают и не тратят `fx` (бот).
  final bool enabled;

  List<Particle> list = [];
  List<Ring> rings = [];

  static const double ringSpeed = 1.6, ringLife = 4.5;
  static const int ringMax = 24;

  double _r() => fx.nextDouble();

  void spawn(Particle q) {
    if (!enabled) return;
    if (q.type == 'smoke') {
      // Клуб дыма: растёт от size до grow (постоянная tau), тянется к ветру и к скорости подъёма lift
      q.age = 0;
      q.grow ??= q.size + 0.5 * q.max;
      q.tau ??= q.max * 0.5;
      q.drag ??= 1.8;
      q.lift ??= q.g / 1.8;
      q.g = 0; // подъём задаёт lift
      q.peak ??= 0.5;
      q.ph = _r() * 6.28;
      q.f = 0.5 + _r();
      q.tex = (_r() * 6).floor();
    } else if (q.type == 'flame' || q.type == 'ember') {
      q.ph = _r() * 6.28;
      q.f = 0.5 + _r();
      q.tex = (_r() * 6).floor();
    }
    list.add(q);
  }

  /// Пороховой дым выстрела: струя из ствола гаснет за полсекунды, потом облако висит 6–10 с.
  void gunSmoke(double x, double y, double dx, double dy, num powder) {
    if (!enabled) return;
    final base = math.atan2(dy, dx), k = 0.6 + powder * 0.1, n = 8 + powder * 2;
    for (var i = 0; i < n; i++) {
      final a = base + (_r() - 0.5) * 0.45,
          sp = (1.5 + _r() * 8) * k,
          life = 6 + _r() * 4;
      spawn(
        Particle(
          type: 'smoke',
          x: x + dx * 0.2,
          y: y + dy * 0.2,
          vx: math.cos(a) * sp,
          vy: math.sin(a) * sp,
          size: 0.2 + _r() * 0.2,
          grow: (1 + _r() * 1.1) * k,
          tau: 1.1 + _r(),
          life: life,
          max: life,
          peak: 0.4 + _r() * 0.25,
          drag: 2 + _r(),
          lift: 0.1 + _r() * 0.1,
          color: [228, 226, 218],
        ),
      );
    }
    sparks(x, y, dx, dy);
  }

  void sparks(double x, double y, double dirX, double dirY) {
    if (!enabled) return;
    for (var i = 0; i < 6; i++) {
      spawn(
        Particle(
          type: 'spark',
          x: x,
          y: y,
          vx: dirX * (6 + _r() * 6) + (_r() - 0.5) * 3,
          vy: dirY * (6 + _r() * 6) + (_r() - 0.5) * 3,
          g: 0,
          size: 0.07,
          life: 0.15 + _r() * 0.1,
          max: 0.25,
          color: [255, 200, 90],
        ),
      );
    }
  }

  void smoke(double x, double y, double dirX, double dirY, [int n = 12]) {
    if (!enabled) return;
    for (var i = 0; i < n; i++) {
      final sp = 1 + _r() * 3;
      spawn(
        Particle(
          type: 'smoke',
          x: x,
          y: y,
          vx: dirX * sp + (_r() - 0.5),
          vy: dirY * sp + _r() * 0.8,
          g: 0.6,
          size: 0.25 + _r() * 0.35,
          life: 1.2 + _r(),
          max: 2.2,
          color: [220, 220, 215],
        ),
      );
    }
    sparks(x, y, dirX, dirY);
  }

  /// Круг на воде: пакет бежит от точки удара в обе стороны и затухает. amp — начальная высота, м.
  void ring(double x, double amp) {
    if (!enabled) return;
    if (rings.length >= ringMax) rings.removeAt(0);
    rings.add(Ring(x, amp, physics.time));
  }

  /// Сумма кругов в точке x на момент t (м).
  double ringHeight(double x, double t) {
    if (!enabled) return 0;
    double h = 0;
    for (final r in rings) {
      final age = t - r.t0;
      if (age < 0 || age > ringLife) continue;
      final u = x - r.x, fade = r.amp * math.exp(-age / 1.5);
      if (u.abs() > 1.2 + ringSpeed * age) continue;
      // Яма на месте удара, затем два пакета: вправо и влево
      h -= r.amp * 1.4 * math.exp(-u * u / 0.06 - age / 0.18);
      final sg = 0.22 + 0.35 * age, front = ringSpeed * age;
      for (final d in [u - front, u + front]) {
        h += fade * math.cos(d * 7.5) * math.exp(-d * d / (2 * sg * sg));
      }
    }
    return h;
  }

  static int _round(double v) => (v + 0.5).floor(); // Math.round

  /// Падение в воду: корона из капель, через миг — опадающий столб, водяная пыль, круги и пенное пятно.
  /// (vx, vy) — скорость входа; без неё — отвесное падение с силой power.
  /// Если (x, y) не у поверхности (брызги из пробоины в борту) — только капли.
  void splash(double x, double y, double power, [double? vx0, double? vy0]) {
    if (!enabled) return;
    final vx = vx0 ?? 0, vy = vy0 ?? -power;
    final surf = physics.waterY(x), atSurface = (y - surf).abs() < 0.3;
    final hyp = math.sqrt(vx * vx + vy * vy);
    final speed = hyp == 0 ? power : hyp, k = math.min(1.0, speed / 14);
    final steep = math.min(1.0, vy.abs() / (speed == 0 ? 1 : speed));
    final flat = 1 - steep, dir = vx == 0 ? 1.0 : vx.sign;
    // Корона: при отвесном падении поровну в обе стороны, при пологом — большей частью вперёд
    final n = math.min(48.0, 10 + speed * 2);
    for (var i = 0; i < n; i++) {
      final fwd = _r() < 0.5 + 0.45 * flat,
          side = fwd ? dir : -dir,
          kk = fwd ? 1.0 : 1 - 0.6 * flat;
      spawn(
        Particle(
          type: 'drop',
          x: x + side * _r() * 0.15,
          y: y,
          vx:
              side *
              (0.8 + _r() * (1.5 + 2 * k)) *
              kk *
              (fwd ? 1 + 1.5 * flat : 1),
          vy: (1.5 + _r() * (2.5 + 5 * k)) * kk * (1 - 0.35 * flat),
          size: 0.05 + _r() * 0.07,
          life: 0.5 + _r() * 0.6,
          max: 1.1,
          color: [225, 242, 255],
        ),
      );
    }
    if (!atSurface) return;
    // Пологий вход: веер брызг низко над водой по ходу ядра
    for (var i = 0; i < _round(20 * flat * k); i++) {
      spawn(
        Particle(
          type: 'drop',
          x: x + dir * _r() * 0.3,
          y: surf + 0.02,
          vx: dir * (2 + _r() * 0.45 * vx.abs()),
          vy: 0.8 + _r() * 2.2,
          size: 0.04 + _r() * 0.05,
          life: 0.6 + _r() * 0.4,
          max: 1,
          color: [232, 246, 255],
        ),
      );
    }
    // Столб высотой H, наклонён по ходу ядра на tilt
    final bigH = (1 + 2.6 * k) * (0.35 + 0.65 * steep),
        tilt = dir * 0.75 * flat,
        m = _round((14 + 30 * k) * (0.5 + 0.5 * steep));
    for (var i = 0; i < m; i++) {
      final h = bigH * (0.35 + 0.65 * _r()), up = math.sqrt(2 * 9.8 * h);
      spawn(
        Particle(
          type: 'drop',
          delay: 0.08 + _r() * 0.12,
          x: x + (_r() - 0.5) * 0.3,
          y: surf,
          vx: (_r() - 0.5) * 0.8 + tilt * up,
          vy: up,
          size: 0.08 + _r() * 0.09,
          life: 2 * math.sqrt(2 * h / 9.8) + 0.3,
          max: 2 * math.sqrt(2 * bigH / 9.8) + 0.3,
          color: [238, 248, 255],
        ),
      );
    }
    // Водяная пыль вдоль столба
    final nm = _round(3 + 6 * k);
    for (var i = 0; i < nm; i++) {
      final f = (i + _r()) / nm;
      spawn(
        Particle(
          type: 'smoke',
          delay: 0.1 + f * 0.35,
          x: x + (_r() - 0.5) * 0.4 + tilt * bigH * f * 0.85,
          y: surf + bigH * f * 0.85,
          vx: (_r() - 0.5) * 0.3 + dir * flat * 0.6,
          vy: 0,
          size: 0.2,
          grow: 0.4 + 0.5 * k,
          tau: 0.35,
          life: 1.3 + _r() * 0.9,
          max: 2.2,
          peak: 0.65,
          drag: 2,
          lift: -0.1,
          color: [242, 246, 250],
        ),
      );
    }
    // Круги — от вертикальной части удара; пена смещена и вытянута по ходу ядра
    ring(x, (0.1 + 0.15 * k) * (0.55 + 0.45 * steep));
    spawn(
      Particle(
        type: 'foam',
        x: x + dir * flat * (0.4 + 0.6 * k),
        y: surf,
        g: 0,
        size: 0.25 + 0.25 * k,
        grow: (0.8 + 1.0 * k) * (1 + 0.8 * flat),
        life: 4 + 2 * k,
        max: 4 + 2 * k,
      ),
    );
  }

  /// Капля упала обратно в воду: короткий белый штрих на поверхности.
  void fleck(double x) {
    if (!enabled) return;
    spawn(
      Particle(
        type: 'foam',
        x: x,
        y: physics.waterY(x),
        g: 0,
        size: 0.05,
        grow: 0.18,
        life: 0.5,
        max: 0.5,
        fleck: true,
      ),
    );
  }

  void debris(double x, double y, List<double> color, [int n = 8]) {
    if (!enabled) return;
    for (var i = 0; i < n; i++) {
      spawn(
        Particle(
          type: 'chip',
          x: x,
          y: y,
          vx: (_r() - 0.5) * 6,
          vy: _r() * 6,
          size: 0.06 + _r() * 0.1,
          life: 0.8 + _r() * 0.8,
          max: 1.6,
          color: color,
          rot: _r() * 6,
        ),
      );
    }
    for (var i = 0; i < 4; i++) {
      spawn(
        Particle(
          type: 'smoke',
          x: x,
          y: y,
          vx: (_r() - 0.5) * 1.5,
          vy: _r(),
          g: 0.3,
          size: 0.2 + _r() * 0.3,
          life: 0.8 + _r() * 0.6,
          max: 1.4,
          color: [180, 170, 155],
        ),
      );
    }
  }

  /// Щепа от удара в корпус: часть плавает на волне, часть тонет.
  void splinters(double x, double y, double energy) {
    if (!enabled) return;
    final s = cfg.splinters;
    var alive = 0;
    for (final p in list) {
      if (p.type == 'splinter') alive++;
    }
    final n = math.min(math.min(6, 2 + (energy / 150).floor()), s.max - alive);
    for (var i = 0; i < n; i++) {
      final float = _r() < s.floatShare,
          life = s.life[0] + _r() * (s.life[1] - s.life[0]);
      final k = 0.8 + _r() * 0.4, w = cfg.brick.wood.color;
      spawn(
        Particle(
          type: 'splinter',
          float: float,
          x: x,
          y: y,
          vx: (_r() - 0.5) * 6,
          vy: 1 + _r() * 4,
          size: 0.06 + _r() * 0.08,
          rot: _r() * 6,
          spin: (_r() - 0.5) * 16,
          drift: (_r() - 0.5) * 0.4,
          life: life,
          max: life,
          color: float ? [w[0] * k, w[1] * k, w[2] * k] : [62, 50, 38],
        ),
      );
    }
  }

  /// Подводный взрыв бомбы на глубине depth под поверхностью y: сначала белёсый купол, затем столб.
  void waterBlast(double x, double y, double depth) {
    if (!enabled) return;
    final k = math.max(0.5, 1 - depth / 3); // чем глубже, тем ниже столб
    spawn(
      Particle(
        type: 'dome',
        x: x,
        y: y,
        g: 0,
        size: 0.9 + 1.4 * k,
        life: 0.5,
        max: 0.5,
      ),
    );
    ring(x, 0.35 * k);
    spawn(
      Particle(
        type: 'foam',
        x: x,
        y: y,
        g: 0,
        size: 0.6,
        grow: 2.0,
        life: 7,
        max: 7,
      ),
    );
    for (var i = 0; i < 160; i++) {
      final spread = (_r() - 0.5) * 2;
      spawn(
        Particle(
          type: 'drop',
          delay: 0.15 + _r() * 0.15,
          x: x + spread * 0.8,
          y: y,
          vx: spread * 2.5 + (_r() - 0.5) * 1.5,
          vy: (7 + _r() * 7) * k * (1 - spread.abs() * 0.45),
          size: 0.06 + _r() * 0.1,
          life: 1.6 + _r() * 1.0,
          max: 2.6,
          color: [220, 240, 255],
        ),
      );
    }
    // Белая пена и водяная пыль над столбом
    for (var i = 0; i < 24; i++) {
      spawn(
        Particle(
          type: 'smoke',
          delay: 0.2,
          x: x + (_r() - 0.5) * 1.6,
          y: y + _r() * 3 * k,
          vx: (_r() - 0.5) * 1.2,
          vy: 1 + _r() * 3 * k,
          g: 0.4,
          size: 0.35 + _r() * 0.5,
          life: 1.4 + _r(),
          max: 2.4,
          color: [235, 242, 248],
        ),
      );
    }
  }

  /// Взрыв бомбы: вспышка огня, искры-осколки во все стороны, клуб тёмного дыма.
  void blast(double x, double y) {
    if (!enabled) return;
    for (var i = 0; i < 26; i++) {
      final a = _r() * math.pi * 2, sp = 1 + _r() * 3.5;
      spawn(
        Particle(
          type: 'flame',
          x: x,
          y: y,
          vx: math.cos(a) * sp,
          vy: math.sin(a) * sp + 0.8,
          g: 0,
          size: 0.2 + _r() * 0.3,
          life: 0.2 + _r() * 0.25,
          max: 0.45,
          color: [255, (170 + _r() * 70).floor().toDouble(), 60],
        ),
      );
    }
    for (var i = 0; i < 18; i++) {
      final a = _r() * math.pi * 2, sp = 6 + _r() * 9;
      spawn(
        Particle(
          type: 'spark',
          x: x,
          y: y,
          vx: math.cos(a) * sp,
          vy: math.sin(a) * sp,
          g: -9.8,
          size: 0.06,
          life: 0.25 + _r() * 0.25,
          max: 0.5,
          color: [255, 210, 110],
        ),
      );
    }
    for (var i = 0; i < 16; i++) {
      spawn(
        Particle(
          type: 'smoke',
          x: x + (_r() - 0.5) * 0.8,
          y: y + (_r() - 0.3) * 0.8,
          vx: (_r() - 0.5) * 3,
          vy: 0.4 + _r() * 1.5,
          g: 0.4,
          size: 0.35 + _r() * 0.4,
          grow: 1.1 + _r(),
          tau: 1,
          life: 4 + _r() * 3,
          max: 7,
          peak: 0.7,
          drag: 2,
          lift: 0.3,
          color: [75, 70, 64],
        ),
      );
    }
  }

  /// Щепа на воде: плавучая держится на поверхности и сносится, тяжёлая тонет.
  /// true — частица уже обновлена.
  bool updateSplinter(Particle p, double dt) {
    final surf = physics.waterY(p.x);
    if (!p.wet && p.y > surf) {
      p.rot += p.spin * dt; // ещё летит — общая физика
      return false;
    }
    if (!p.wet) {
      p.wet = true;
      p.vx *= 0.2;
      p.vy = 0;
      p.spin = 0;
    }
    p.life -= dt;
    if (p.float) {
      p.x += (p.vx + p.drift) * dt;
      p.vx *= 0.98;
      p.y = surf;
      // наклон по волне: разность высоты воды в двух точках рядом
      p.rot = math.atan2(
        physics.waterY(p.x + 0.1) - physics.waterY(p.x - 0.1),
        0.2,
      );
    } else {
      p.x += p.vx * dt;
      p.vx *= 0.95;
      p.y -= cfg.splinters.sinkSpeed * dt;
      p.rot += 0.5 * dt;
    }
    return true;
  }

  void update(double dt) {
    if (!enabled) return;
    final t = physics.time;
    final wind = cfg.weather.wind;
    if (rings.isNotEmpty && t - rings[0].t0 > ringLife) {
      rings = rings.where((r) => t - r.t0 <= ringLife).toList();
    }
    var flecks = 0;
    // По индексу: fleck() дописывает в конец, и JS-цикл такие частицы тоже обходит
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      if (p.delay > 0) {
        p.delay -= dt; // ещё не появилась: не движется, не стареет, не рисуется
        continue;
      }
      if (p.type == 'splinter' && updateSplinter(p, dt)) continue;
      if (p.type == 'bubble') {
        // Пузырь всплывает, покачиваясь, и лопается у поверхности
        p.x += math.sin(t * 6 + p.ph) * 0.15 * dt;
        p.y += p.vy * dt;
        p.life -= dt;
        if (p.y >= physics.waterY(p.x)) p.life = 0;
        continue;
      }
      if (p.type == 'foam' || p.type == 'dome') {
        // Пена держится на поверхности и сносится ветром; купол стоит на месте
        p.age += dt;
        if (p.type == 'foam') {
          p.x += wind * 0.15 * dt;
          p.y = physics.waterY(p.x);
        }
        p.life -= dt;
        continue;
      }
      p.vy += p.g * dt;
      if (p.type == 'smoke') {
        final k = math.min(1.0, p.drag! * dt);
        p.age += dt;
        p.vx += (wind - p.vx) * k + math.sin(t * p.f + p.ph) * 0.3 * dt;
        p.vy +=
            (p.lift! - p.vy) * k + math.cos(t * p.f * 1.3 + p.ph) * 0.2 * dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.life -= dt;
        continue;
      }
      if (p.type == 'ember') {
        // Искра пожара: тянется к ветру и к подъёму 0,8 м/с, петляет в восходящем потоке
        p.vx +=
            (wind - p.vx) * math.min(1.0, 1.2 * dt) +
            math.sin(t * 3 * p.f + p.ph) * 1.5 * dt;
        p.vy += (0.8 - p.vy) * math.min(1.0, 0.8 * dt);
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.life -= dt;
        continue;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.life -= dt;
      if (p.type == 'drop' && p.vy < 0 && p.y < physics.waterY(p.x)) {
        p.life = 0;
        if (p.size > 0.08 && flecks < 6 && p.y > physics.waterY(p.x) - 0.3) {
          flecks++;
          fleck(p.x);
        }
      }
    }
    list.removeWhere((p) => p.life <= 0);
  }
}

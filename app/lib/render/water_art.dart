/// Вода «реалистичная» (`js/render.js:695-976`): толща с градиентом, полосы по наклону волн, блики под солнцем,
/// пена на гребнях, кромка с рябью, круги от падений и бурун у носа, дно, лучи и каустики.
/// Только рисунок поверх `Physics.waterY`: физика и баланс не затрагиваются.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:core/core.dart';

import '../battle/camera.dart';
import 'bake/caustics_bake.dart';
import 'bake/noise.dart' as nz;
import 'bake/sky_bake.dart' show sun;
import 'render_debug.dart';
import 'scene_art.dart';

/// Камень или водоросль на дне (`Render.seabedItems`).
typedef SeabedItem = ({double x, String kind, double size, int n, double ph});

/// Горб воды перед носом идущего корабля (`Render.bows`).
typedef Bow = ({double x, int dir, double a});

/// Дно: камни и водоросли на дне и подводном склоне, раскладка — от id уровня (`Render.seabedItems`).
/// [width] — ширина мира (`CFG.world.width`).
List<SeabedItem> buildSeabedItems(String id, double width) {
  final seed = nz.seedOf(id);
  final items = <SeabedItem>[];
  double x = -1;
  for (int i = 0; x < width + 1; i++) {
    double h(int j) => nz.hash2(i, j, seed);
    x += 0.5 + h(1) * 1.4;
    final rock = h(2) < 0.45;
    items.add((
      x: x,
      kind: rock ? 'rock' : 'weed',
      size: rock ? 0.15 + h(3) * 0.35 : 0.4 + h(3) * 0.9,
      n: 2 + (h(4) * 3).toInt(),
      ph: h(5) * 6.28,
    ));
  }
  return items;
}

double _clamp(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

/// Состояние рисунка воды одного рендерера: буруны, кэши и переиспользуемые `Path`/`Paint`.
class WaterArt {
  /// Плотность пикселей (не больше 2): веб считает толщину линий в физических px, порт рисует в логических.
  double dpr = 2;

  /// Буруны у носов идущих кораблей — раз за кадр (`updateBows`).
  List<Bow> bows = const [];

  final Map<String, List<SeabedItem>> _seabed = {};

  final ui.Path _body = ui.Path();
  final ui.Path _band = ui.Path();
  final ui.Path _line = ui.Path();
  final ui.Path _bubbles = ui.Path();
  final List<ui.Path> _foam = [ui.Path(), ui.Path(), ui.Path(), ui.Path(), ui.Path()];
  final ui.Path _depthPath = ui.Path();

  final ui.Paint _bodyPaint = ui.Paint();
  final ui.Paint _bandPaint = ui.Paint();
  final ui.Paint _fill = ui.Paint();
  final ui.Paint _foamPaint = ui.Paint()..style = ui.PaintingStyle.stroke;
  final ui.Paint _edge = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..color = const ui.Color.fromRGBO(225, 242, 250, 0.55);
  final ui.Paint _weed = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round
    ..color = const ui.Color.fromRGBO(24, 66, 58, 0.55);
  final ui.Paint _ray = ui.Paint();
  final ui.Paint _caus = ui.Paint()
    ..blendMode = ui.BlendMode.plus
    ..filterQuality = ui.FilterQuality.high;

  // Градиент тела воды: пересоздаётся, только когда меняется положение (камера).
  double _bodyY0 = double.nan, _bodyY1 = double.nan;

  // Контекст кадра (выставляет drawWater / drawWaterProfile).
  late BattleCamera _cam;
  late GameConfig _cfg;
  late Physics _phys;
  late Terrain _terrain;
  late Particles _particles;
  late String _levelId;
  List<ui.Image> _caustics = const [];

  void _setGame(BattleCamera cam, Game game, SharedArt? shared) {
    _cam = cam;
    _cfg = game.cfg;
    _phys = game.physics;
    _terrain = game.terrain;
    _particles = game.particles;
    _levelId = game.level?.id ?? 'menu';
    _caustics = shared?.caustics ?? const [];
  }

  double get _s => _cam.scale;

  /// Толщина линии `max(1, k·s)` физических px веба — в логических.
  double _lw(double k) => math.max(1.0, k * _cam.scale * dpr) / dpr;

  /// Дно: раскладка по id уровня, считается один раз на (id, ширину мира).
  List<SeabedItem> seabedItems(String id, double width) =>
      _seabed.putIfAbsent('$id|$width', () => buildSeabedItems(id, width));

  /// `Render.waterRipple`: рябь кромки до 4 см плюс круги и буруны. Нужна и частицам воды (пена, капли).
  double waterRipple(double x, double t, Particles particles) =>
      0.022 * math.sin(x * 9.1 - t * 5.3) + 0.014 * math.sin(x * 15.7 + t * 7.1) + waterExtra(x, t, particles);

  /// `Render.waterExtra`: круги от падений и бурун — горб воды перед носом идущего корабля.
  double waterExtra(double x, double t, Particles particles) {
    double h = particles.rings.isNotEmpty ? particles.ringHeight(x, t) : 0;
    for (final b in bows) {
      final u = (x - b.x) * b.dir;
      if (u > -0.8 && u < 1.3) {
        final q = (u - 0.12) / 0.4;
        h += b.a * math.exp(-q * q);
      }
    }
    return h;
  }

  /// `Render.updateBows`: носы идущих кораблей — раз за кадр, перед рисованием воды.
  void updateBows(Game game) {
    final list = <Bow>[];
    for (final s in game.ships) {
      if (!s.alive || s.removed) continue;
      final v = s.hull.linearVelocity.x;
      if (v.abs() < 0.12) continue;
      final dir = v > 0 ? 1 : -1;
      list.add((x: s.hull.position.x + dir * (s.halfWidthAt(0) + 0.1), dir: dir, a: math.min(0.22, 0.2 * v.abs())));
    }
    bows = list;
  }

  /// `Render.drawWater`: вода сцены; при профиле берега — по мокрым отрезкам.
  /// [shared] — каустики (`null`, пока не загружены — тогда без них).
  void drawWater(ui.Canvas canvas, BattleCamera cam, Game game, SharedArt? shared) {
    _setGame(cam, game, shared);
    updateBows(game);
    _drawWaterScene(canvas);
  }

  /// Вода без боя (фон экранов): без кораблей, частиц и бурунов.
  void drawWaterBackdrop(
    ui.Canvas canvas,
    BattleCamera cam,
    GameConfig cfg,
    Physics physics,
    Terrain terrain,
    Particles particles,
    String levelId,
    SharedArt? shared,
  ) {
    _cam = cam;
    _cfg = cfg;
    _phys = physics;
    _terrain = terrain;
    _particles = particles;
    _levelId = levelId;
    _caustics = shared?.caustics ?? const [];
    bows = const [];
    _drawWaterScene(canvas);
  }

  void _drawWaterScene(ui.Canvas canvas) {
    final cam = _cam;
    if (_cfg.shore.profile != null) return _drawWaterProfile(canvas);
    final cfg = _cfg, S = cfg.shore, w = _phys;
    final x1 = math.max(cfg.world.width + 1, cam.maxX + 1);
    // Где поверхность воды встречается со склоном берега (волна набегает — точка гуляет)
    double xi = S.edgeX;
    while (xi < S.slopeEndX && _terrain.groundY(xi) > w.waterY(xi)) {
      xi += 0.02;
    }
    // Вода: от уреза (на 1 м в сушу) по волне вправо и до низа кадра; край у берега даёт маска земли
    final xa = xi - 1, yb = _bottomY();
    drawWaterSpan(canvas, xa, x1, (p) => p
      ..lineTo(cam.sx(x1), cam.sy(yb))
      ..lineTo(cam.sx(xa), cam.sy(yb)));

    // Пена наката у берега
    _fill.color = const ui.Color.fromRGBO(240, 250, 255, 0.6);
    final t = w.time;
    for (int i = 0; i < 4; i++) {
      final fx = xi + 0.1 + i * 0.18 + math.sin(t * 3 + i) * 0.05;
      canvas.drawCircle(
        cam.p(fx, w.waterY(fx) + 0.03),
        (0.07 + 0.03 * math.sin(t * 4 + i * 2)) * _s,
        _fill,
      );
    }
  }

  /// Низ тела воды: как в вебе (`world.bottom − 1`), но не выше нижнего края кадра.
  double _bottomY() => math.min(_cfg.world.bottom - 1, _cam.minY - 0.5);

  /// `Render.drawWaterProfile`: полигон между волной и рельефом на каждом «мокром» отрезке.
  void drawWaterProfile(ui.Canvas canvas, BattleCamera cam, Game game, SharedArt? shared) {
    _setGame(cam, game, shared);
    updateBows(game);
    _drawWaterProfile(canvas);
  }

  void _drawWaterProfile(ui.Canvas canvas) {
    final cam = _cam;
    final x1 = math.max(_cfg.world.width + 1, cam.maxX + 1);
    final x0 = math.min(-1.0, cam.minX - 1);
    final spans = <(double, double)>[];
    double? xa, xb;
    final n = ((x1 - x0) / 0.05).floor();
    for (int i = 0; i <= n; i++) {
      final x = x0 + i * 0.05;
      if (_terrain.groundY(x) < _phys.waterY(x)) {
        xa ??= x;
        xb = x;
      } else if (xa != null) {
        spans.add((xa, xb!));
        xa = null;
      }
    }
    if (xa != null) spans.add((xa, xb!));
    final yb = _bottomY();
    for (final (sa, sb) in spans) {
      // на 1 м в сушу и до низа кадра: край у берега даёт маска земли
      final a = sa - 1, b = sb + 1;
      drawWaterSpan(canvas, a, b, (p) => p
        ..lineTo(cam.sx(b), cam.sy(yb))
        ..lineTo(cam.sx(a), cam.sy(yb)));
    }
  }

  /// `Render.drawWaterSpan`: отрезок поверхности a..b; [bottom] замыкает полигон снизу от b к a.
  void drawWaterSpan(ui.Canvas canvas, double a, double b, void Function(ui.Path body) bottom) {
    if (b - a < 0.05) return;
    final cam = _cam, phys = _phys, cfg = _cfg;
    final s = cam.scale, L = cfg.water.level, t = phys.time, fog = cfg.weather.fog;
    final particles = _particles;
    final xs = <double>[a];
    for (double x = (a * 10 + 1e-6).ceil() / 10; x < b - 1e-6; x += 0.1) {
      xs.add(x);
    }
    xs.add(b);
    final n = xs.length;
    final px = Float64List(n), ys = Float64List(n), wy = Float64List(n), sl = Float64List(n);
    for (int i = 0; i < n; i++) {
      final x = xs[i];
      px[i] = cam.sx(x);
      wy[i] = phys.waterY(x);
      ys[i] = wy[i] + waterRipple(x, t, particles);
      sl[i] = (phys.waterY(x + 0.08) - phys.waterY(x - 0.08)) / 0.16; // < 0 — склон к солнцу
    }
    final body = _body..reset();
    body.moveTo(px[0], cam.sy(ys[0]));
    for (int i = 1; i < n; i++) {
      body.lineTo(px[i], cam.sy(ys[i]));
    }
    bottom(body);
    body.close();

    final gy0 = cam.sy(L + 0.4), gy1 = cam.sy(cfg.water.seabedY);
    if (gy0 != _bodyY0 || gy1 != _bodyY1) {
      _bodyPaint.shader = ui.Gradient.linear(
        ui.Offset(0, gy0),
        ui.Offset(0, gy1),
        const [
          ui.Color.fromRGBO(58, 134, 168, 0.76),
          ui.Color.fromRGBO(28, 88, 124, 0.85),
          ui.Color.fromRGBO(8, 32, 58, 0.94),
        ],
        const [0, 0.35, 1],
      );
      _bodyY0 = gy0;
      _bodyY1 = gy1;
    }
    canvas.drawPath(body, _bodyPaint);

    canvas.save();
    canvas.clipPath(body);
    if (!RenderDebug.off('wdepth')) RenderDebug.time('wdepth', () => _drawWaterDepth(canvas, a, b, t, fog));

    // Светлая кромка у склонов к солнцу, тень у обратных: вложенные полосы — мягкий спад вглубь
    if (!RenderDebug.off('wbands')) {
      // Индексы вершин — Uint16: при очень длинной воде (> 6500 точек) — прежний способ
      if (RenderDebug.name == 'oldbands' || _lightDepths.length * n * 2 > 65535) {
        _bandsByPaths(canvas, px, ys, sl, n);
      } else {
        _bandsByVertices(canvas, px, ys, sl, n, 150, 214, 234, (k) => (0.08 - k * 0.75) / 5, _lightDepths);
        _bandsByVertices(canvas, px, ys, sl, n, 8, 36, 64, (k) => k * 0.12, _darkDepths);
      }
    }

    // Солнечные блики под солнцем (x ≈ 38), в тумане гаснут
    if (fog < 1 && !RenderDebug.off('wfoam')) {
      for (int i = 0; i < 70; i++) {
        final x = sun.x - 10 + i * 0.3;
        if (x < a || x > b) continue;
        final w = math.exp(-((x - sun.x) * (x - sun.x)) / 30) * (1 - fog);
        if ((phys.waterY(x + 0.08) - phys.waterY(x - 0.08)) / 0.16 > 0.02) continue;
        final y0 = phys.waterY(x) + waterRipple(x, t, particles);
        for (int j = 0; j < 3; j++) {
          final h = nz.hash2(i, j * 131 + (t * 5 + i * 0.37).floor(), 7);
          if (h < 0.62) continue;
          final len = (0.12 + (h - 0.62) * 0.8) * (1 - j * 0.25);
          _fill.color = ui.Color.fromRGBO(255, 250, 225, _clamp(w * (h - 0.62) * 2.4, 0, 1));
          canvas.drawRect(
            ui.Rect.fromLTWH(cam.sx(x - len / 2), cam.sy(y0 - 0.04 - j * 0.11) - 0.012 * s, len * s, _lw(0.025)),
            _fill,
          );
        }
      }
    }

    // Пена: пятна шума, плывут с главной волной, гуще на гребнях; 4 ступени толщины — 4 обводки
    for (final p in _foam) {
      p.reset();
    }
    final bubbles = _bubbles..reset();
    final tb = (t * 2).floor(), rb = math.max(0.8, 0.025 * cam.scale * dpr) / dpr;
    final extra = particles.rings.isNotEmpty || bows.isNotEmpty;
    final aRound = (a * 10 + 0.5).floor();
    final nf = RenderDebug.off('wfoam') ? 0 : n - 1;
    for (int i = 0; i < nf; i++) {
      final x = xs[i], c = (wy[i] - L) / 0.3;
      // Гребни кругов от падений и бурун у носа тоже в пене
      final rh = extra ? waterExtra(x, t, particles) : 0.0;
      if (c <= 0 && rh <= 0.02) continue;
      final nzv = nz.vnoise((x - 1.6 * t) * 1.8, t * 0.25, 1 << 20, 5);
      final d = math.max(_clamp(c * 2, 0, 1) * _clamp((nzv - 0.3) * 2.5, 0, 1), _clamp((rh - 0.02) / 0.05, 0, 0.9));
      if (d <= 0.02) continue;
      final q = (d * 4).ceil();
      _foam[q]
        ..moveTo(px[i], cam.sy(ys[i] - 0.01))
        ..lineTo(px[i + 1], cam.sy(ys[i + 1] - 0.01));
      if (nz.hash2(i + aRound, tb, 9) < d * 0.5) {
        final by = cam.sy(ys[i] - 0.06 - nz.hash2(i, 3, 9) * 0.18);
        bubbles.addOval(ui.Rect.fromCircle(center: ui.Offset(px[i], by), radius: rb));
      }
    }
    for (int q = 1; q <= 4; q++) {
      _foamPaint
        ..color = ui.Color.fromRGBO(240, 250, 255, 0.35 + 0.55 * q / 4)
        ..strokeWidth = _lw(0.03 + 0.08 * q / 4);
      canvas.drawPath(_foam[q], _foamPaint);
    }
    _fill.color = const ui.Color.fromRGBO(235, 248, 255, 0.3);
    canvas.drawPath(bubbles, _fill);
    canvas.restore();

    // Тонкая светлая кромка поверхности
    final line = _line..reset();
    line.moveTo(px[0], cam.sy(ys[0]));
    for (int i = 1; i < n; i++) {
      line.lineTo(px[i], cam.sy(ys[i]));
    }
    _edge.strokeWidth = _lw(0.025);
    canvas.drawPath(line, _edge);
  }

  /// Нижние края вложенных полос (м вглубь) — те же циклы, что в вебе: `for (d = 0.12; d <= 0.75; d += 0.15)`.
  static final List<double> _lightDepths = _depths(0.12, 0.75);
  static final List<double> _darkDepths = _depths(0.1, 0.55);
  static List<double> _depths(double from, double to) => [for (double d = from; d <= to; d += 0.15) d];

  Float32List _vPos = Float32List(0);
  Int32List _vCol = Int32List(0);
  Uint16List _vIdx = Uint16List(0);
  final ui.Paint _vPaint = ui.Paint();

  /// Вложенные полосы одного цвета одним вызовом: k полос с долей a поверх друг друга — это
  /// 1 − (1 − a)^k, поэтому каждый ряд между краями полос рисуется один раз с итоговой долей.
  /// Цвет по склону — в вершинах (как горизонтальный градиент веба, но без перекрытий).
  void _bandsByVertices(ui.Canvas canvas, Float64List px, Float64List ys, Float64List sl, int n, int r, int g,
      int bl, double Function(double k) fa, List<double> depths) {
    final cam = _cam, rows = depths.length, nv = rows * n * 2;
    if (nv > 65535 || n < 2) return;
    if (_vPos.length < nv * 2) _vPos = Float32List(nv * 2);
    if (_vCol.length < nv) _vCol = Int32List(nv);
    if (_vIdx.length < rows * (n - 1) * 6) _vIdx = Uint16List(rows * (n - 1) * 6);
    final rgb = (r << 16) | (g << 8) | bl;
    int v = 0, ix = 0;
    for (int row = 0; row < rows; row++) {
      final top = row == 0 ? -0.05 : depths[row - 1], bot = depths[row], k = rows - row;
      for (int i = 0; i < n; i++) {
        final a = _clamp(fa(sl[i]), 0, 1);
        final c = ((1 - math.pow(1 - a, k)) * 255).round() << 24 | rgb;
        final x = px[i];
        _vPos[v * 2] = x;
        _vPos[v * 2 + 1] = cam.sy(ys[i] - top);
        _vCol[v] = c;
        _vPos[v * 2 + 2] = x;
        _vPos[v * 2 + 3] = cam.sy(ys[i] - bot);
        _vCol[v + 1] = c;
        if (i < n - 1) {
          _vIdx[ix++] = v;
          _vIdx[ix++] = v + 1;
          _vIdx[ix++] = v + 2;
          _vIdx[ix++] = v + 1;
          _vIdx[ix++] = v + 3;
          _vIdx[ix++] = v + 2;
        }
        v += 2;
      }
    }
    final vert = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(_vPos, 0, nv * 2),
      colors: Int32List.sublistView(_vCol, 0, nv),
      indices: Uint16List.sublistView(_vIdx, 0, ix),
    );
    canvas.drawVertices(vert, ui.BlendMode.dst, _vPaint);
    vert.dispose();
  }

  /// Прежний способ (как в вебе): каждая полоса — путь с горизонтальным градиентом. Для сравнения (`oldbands`).
  void _bandsByPaths(ui.Canvas canvas, Float64List px, Float64List ys, Float64List sl, int n) {
    final cam = _cam;
    ui.Path band(double o0, double o1) {
      final p = _band..reset();
      p.moveTo(px[0], cam.sy(ys[0] - o0));
      for (int i = 1; i < n; i++) {
        p.lineTo(px[i], cam.sy(ys[i] - o0));
      }
      for (int i = n - 1; i >= 0; i--) {
        p.lineTo(px[i], cam.sy(ys[i] - o1));
      }
      p.close();
      return p;
    }

    void bySlope(int r, int g, int bl, double Function(double k) fa) {
      final span = px[n - 1] - px[0] == 0 ? 1.0 : px[n - 1] - px[0];
      final colors = <ui.Color>[], stops = <double>[];
      for (int i = 0; i < n; i += 2) {
        stops.add(_clamp((px[i] - px[0]) / span, 0, 1));
        colors.add(ui.Color.fromRGBO(r, g, bl, _clamp(fa(sl[i]), 0, 1)));
      }
      if (colors.length < 2) {
        colors.add(colors.last);
        stops.add(1);
      }
      _bandPaint.shader = ui.Gradient.linear(ui.Offset(px[0], 0), ui.Offset(px[n - 1], 0), colors, stops);
    }

    bySlope(150, 214, 234, (k) => (0.08 - k * 0.75) / 5);
    for (final d in _lightDepths) {
      canvas.drawPath(band(-0.05, d), _bandPaint);
    }
    bySlope(8, 36, 64, (k) => k * 0.12);
    for (final d in _darkDepths) {
      canvas.drawPath(band(-0.05, d), _bandPaint);
    }
    _bandPaint.shader = null;
  }

  /// `Render.drawWaterDepth`: дно, лучи из солнца и каустики; внутри обрезки по воде.
  void _drawWaterDepth(ui.Canvas canvas, double a, double b, double t, double fog) {
    final cam = _cam, cfg = _cfg, s = cam.scale, L = cfg.water.level;
    final phys = _phys;
    // Дно (видно сквозь воду — тёмное и синеватое)
    final items = seabedItems(_levelId, cfg.world.width);
    _weed.strokeWidth = _lw(0.05);
    for (final it in items) {
      if (it.x < a || it.x > b) continue;
      final gy = _terrain.groundY(it.x);
      if (gy > phys.waterY(it.x) - 0.6) continue;
      final x = cam.sx(it.x), y = cam.sy(gy);
      if (it.kind == 'rock') {
        _fill.color = const ui.Color.fromRGBO(18, 40, 56, 0.55);
        canvas.drawArc(
          ui.Rect.fromCenter(center: ui.Offset(x, y), width: it.size * 2.6 * s, height: it.size * 1.6 * s),
          math.pi,
          math.pi,
          false,
          _fill,
        );
        _fill.color = const ui.Color.fromRGBO(70, 120, 140, 0.25); // блик сверху
        canvas.drawOval(
          ui.Rect.fromCenter(
            center: ui.Offset(x + 0.15 * it.size * s, y - 0.45 * it.size * s),
            width: it.size * 1.2 * s,
            height: it.size * 0.5 * s,
          ),
          _fill,
        );
      } else {
        final p = _depthPath..reset();
        for (int k = 0; k < it.n; k++) {
          final hgt = it.size * (0.6 + 0.4 * ((k * 0.37 + it.ph) % 1)), sway = math.sin(t * 0.9 + it.ph + k) * 0.25 * hgt;
          final bx = x + (k - it.n / 2) * 0.06 * s;
          p
            ..moveTo(bx, y)
            ..quadraticBezierTo(bx + sway * 0.3 * s, y - hgt * 0.6 * s, bx + sway * s, y - hgt * s);
        }
        canvas.drawPath(p, _weed);
      }
    }
    if (fog >= 1) return;
    // Лучи расходятся веером от солнца: края клина лежат на прямых из солнца. Медленно гуляют и мерцают
    if (RenderDebug.off('wrays')) return _drawCaustics(canvas, a, b, t, fog);
    final k = 1 - fog, sx = sun.x, sy = sun.y, top = L + 0.5, len = 4.5, bot = L - len;
    double down(double x) => x + (x - sx) / (sy - top) * (top - bot); // где прямая из солнца через (x, top) выходит на глубину bot
    final ry0 = cam.sy(top), ry1 = cam.sy(bot);
    for (int i = 0; i < 8; i++) {
      final x0 = 13 + i * 5 + math.sin(t * 0.15 + i * 1.7) * 0.5, w0 = 0.35 + 0.3 * (0.5 + 0.5 * math.sin(i * 2.3 + 1));
      final xl = x0 - w0, xr = x0 + w0, bl = down(xl), br = down(xr);
      if (math.max(xr, br) < a || math.min(xl, bl) > b) continue;
      final al = (0.07 + 0.03 * math.sin(t * 0.6 + i * 2.1)) * k;
      _ray.shader = ui.Gradient.linear(
        ui.Offset(0, ry0),
        ui.Offset(0, ry1),
        [ui.Color.fromRGBO(215, 240, 250, _clamp(al, 0, 1)), const ui.Color.fromRGBO(215, 240, 250, 0)],
      );
      final p = _depthPath
        ..reset()
        ..moveTo(cam.sx(xl), ry0)
        ..lineTo(cam.sx(xr), ry0)
        ..lineTo(cam.sx(br), ry1)
        ..lineTo(cam.sx(bl), ry1)
        ..close();
      canvas.drawPath(p, _ray);
    }
    _ray.shader = null;
    _drawCaustics(canvas, a, b, t, fog);
  }

  /// Каустики: две ленты плывут навстречу друг другу, складываются светом.
  void _drawCaustics(ui.Canvas canvas, double a, double b, double t, double fog) {
    if (_caustics.length < 2 || RenderDebug.off('wcaus')) return;
    final cam = _cam, s = cam.scale, L = _cfg.water.level, k = 1 - fog;
    _caus.filterQuality = RenderDebug.fq(ui.FilterQuality.high);
    const lc = causticsLen;
    _caus.color = ui.Color.fromRGBO(255, 255, 255, _clamp(0.2 * k, 0, 1));
    const speeds = [0.18, -0.12];
    for (int j = 0; j < 2; j++) {
      final img = _caustics[j];
      final off = ((t * speeds[j] + j * 5) % lc + lc) % lc, y0 = L + 0.25 + 0.05 * math.sin(t * 0.7 + j);
      final src = ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      for (double x = ((a - off) / lc).floor() * lc + off; x < b; x += lc) {
        canvas.drawImageRect(img, src, ui.Rect.fromLTWH(cam.sx(x), cam.sy(y0), lc * s, causticsH * s), _caus);
      }
    }
  }
}

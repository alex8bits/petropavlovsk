/// Кэш заготовок рисунка боя: запекается при открытии брифинга, живёт, пока ключ совпадает
/// (`GroundArt.build` и `Render.buildSky` веба).
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails, debugPrint, kDebugMode;

import '../battle/camera.dart';
import 'bake/caustics_bake.dart';
import 'bake/ground_bake.dart';
import 'bake/noise.dart';
import 'bake/premultiply.dart';
import 'bake/sky_bake.dart';
import 'bake/sprites_bake.dart';
import 'flags.dart';
import 'ground_art.dart';

/// Цвета дыма, для которых заготовки готовятся при загрузке: `SMOKE_COLORS` веба и водяная пыль.
const List<List<double>> prebuiltSmokeColors = [...smokeColors, waterDustColor];

/// Заготовки на всю игру (дым, пламя, флаги, каустики). Грузятся один раз.
class SharedArt {
  SharedArt._();

  bool ready = true;

  /// Две ленты каустик (сиды 41 и 97, `Render.caustics`).
  List<ui.Image> caustics = const [];

  /// Языки пламени (`Render.flameSet`, 6 штук).
  List<ui.Image> flames = const [];

  /// Клубы дыма по ключу цвета (`puffKey`); цвета из [smokeColors] — готовы после `load`.
  final Map<String, List<ui.Image>> _puffs = {};
  final Map<String, List<double>> _puffColors = {};
  final Set<String> _puffBuilding = {};

  /// Расчёт клубов одного цвета; в тестах подменяется.
  static Future<List<Uint8List>> Function(List<double> color) puffBuilder = (color) => Isolate.run(() => puffSet(color));

  /// Заготовки клубов для цвета [color]. В вебе набор собирается на лету; здесь, если цвета нет в кэше,
  /// сборка идёт в фоне, а пока рисуется ближайший по цвету готовый набор.
  List<ui.Image>? puffsFor(List<double> color) {
    final key = puffKey(color);
    final set = _puffs[key];
    if (set != null) return set;
    if (_puffBuilding.add(key)) {
      if (kDebugMode) debugPrint('Нет заготовки дыма для цвета $color — собирается в фоне');
      _buildPuffs(key, color);
    }
    String? best;
    double bestD = double.infinity;
    for (final e in _puffColors.entries) {
      final c = e.value;
      final d = (c[0] - color[0]) * (c[0] - color[0]) +
          (c[1] - color[1]) * (c[1] - color[1]) +
          (c[2] - color[2]) * (c[2] - color[2]);
      if (d < bestD) {
        bestD = d;
        best = e.key;
      }
    }
    return best == null ? null : _puffs[best];
  }

  Future<void> _buildPuffs(String key, List<double> color) async {
    final c = List<double>.of(color);
    try {
      _puffs[key] = await _toImages(await puffBuilder(c), puffSize, puffSize);
      _puffColors[key] = c;
      _puffBuilding.remove(key);
    } catch (e, st) {
      // Ключ остаётся в _puffBuilding: сборку не перезапускаем каждый кадр, рисуется ближайший цвет
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: st));
    }
  }

  static Future<List<ui.Image>> _toImages(List<Uint8List> set, int w, int h) async {
    final out = <ui.Image>[];
    for (final px in set) {
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(premultiplied(px), w, h, ui.PixelFormat.rgba8888, c.complete);
      out.add(await c.future);
    }
    return out;
  }

  /// Загруженные заготовки (`null`, пока `load` не завершилась): рендерер берёт их отсюда.
  static SharedArt? current;

  static Future<SharedArt>? _loading;

  /// Расчёт ленты каустик; в тестах подменяется.
  static Future<Uint8List> Function(int seed) causticsBuilder = (seed) => Isolate.run(() => buildCaustics(seed));

  /// При ошибке загрузки `_loading` сбрасывается — следующий вызов повторит её.
  static Future<SharedArt> load() => _loading ??= _create().then(
    (a) => current = a,
    onError: (Object e, StackTrace st) {
      _loading = null;
      Error.throwWithStackTrace(e, st);
    },
  );

  static Future<SharedArt> _create() async {
    final a = SharedArt._();
    await Flags.init();
    final bakes = await Future.wait([causticsBuilder(41), causticsBuilder(97)]);
    for (final px in bakes) {
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(premultiplied(px), causticsW, causticsPx, ui.PixelFormat.rgba8888, c.complete);
      a.caustics = [...a.caustics, await c.future];
    }
    final sets = await Future.wait([
      Isolate.run(flameSet),
      for (final c in prebuiltSmokeColors) puffBuilder(c),
    ]);
    a.flames = await _toImages(sets[0], flameW, flameH);
    for (var i = 0; i < prebuiltSmokeColors.length; i++) {
      final key = puffKey(prebuiltSmokeColors[i]);
      a._puffs[key] = await _toImages(sets[i + 1], puffSize, puffSize);
      a._puffColors[key] = prebuiltSmokeColors[i];
    }
    return a;
  }
}

/// Лента неба как картинка: [y0]…[y1] м по высоте.
typedef SkyImage = ({ui.Image img, double y0, double y1});

/// Заготовки одного боя: небо, земля, дальний берег. Ключ — [keyFor].
class SceneArt {
  String? key;
  bool ready = false;

  /// Плотность пикселей, под которую запечены заготовки (не больше 2): по ней рендерер считает толщину линий.
  double dpr = 2;

  /// Ленты неба `[кучевые, перистые]` (пусто, пока не готовы).
  List<SkyImage> skyLayers = const [];
  String? _skyKey;

  /// Земля (`null`, пока не готова). Ключ — полный ключ заготовок.
  GroundArtImage? ground;
  String? _groundKey;

  int _gen = 0;
  String? _pendingKey;
  Future<void>? _pending;

  /// Расчёт лент неба; в тестах подменяется, чтобы считать вызовы.
  static Future<List<SkyLayer>> Function(int seed, double fog) skyBuilder =
      (seed, fog) => Isolate.run(() => buildSky(seed, fog));

  /// Запекание земли (кромка, глубина, фактура); в тестах подменяется.
  static Future<GroundBake> Function(GroundBakeParams p) groundBuilder =
      (p) => Isolate.run(() => p.bake());

  /// Ключ заготовок (js/ground.js:149 плюс масштаб, края камеры).
  static String keyFor({
    required GameConfig cfg,
    required String levelId,
    required BattleCamera cam,
    required double dpr,
  }) =>
      '$levelId|${cfg.shore.kind}|${cfg.scene}|${cfg.weather.fog}|${cam.scale}|'
      '${math.min(dpr, 2.0)}|${cam.minX}|${cam.maxX}|${cam.minY}';

  /// Ключ неба: не зависит от масштаба.
  static String skyKeyFor(String levelId, double fog) => '$levelId|$fog';

  bool matches({
    required GameConfig cfg,
    required String levelId,
    required BattleCamera cam,
    required double dpr,
  }) => ready && key == keyFor(cfg: cfg, levelId: levelId, cam: cam, dpr: dpr);

  /// Готовит заготовки. Тот же ключ, пока идёт расчёт, — тот же Future; новый ключ вытесняет
  /// старый (результат старого отбрасывается). Старое держится, пока не готово новое.
  Future<void> prepare({
    required GameConfig cfg,
    required String levelId,
    required BattleCamera cam,
    required double dpr,
  }) {
    final k = keyFor(cfg: cfg, levelId: levelId, cam: cam, dpr: dpr);
    if (ready && key == k && _pending == null) return Future.value();
    if (_pendingKey == k && _pending != null) return _pending!;
    final gen = ++_gen;
    _pendingKey = k;
    final f = _run(k, gen, levelId, cfg, GroundBakeParams.of(cfg, levelId, cam, dpr), math.min(dpr, 2.0));
    _pending = f;
    return f;
  }

  Future<void> _run(String k, int gen, String levelId, GameConfig cfg, GroundBakeParams gp, double dpr) async {
    try {
      final fog = cfg.weather.fog;
      final sk = skyKeyFor(levelId, fog);
      final needSky = sk != _skyKey, needGround = k != _groundKey;
      // небо и земля считаются параллельно, каждое в своём изоляте
      final done = await Future.wait<Object?>([
        needSky ? skyBuilder(seedOf(levelId), fog) : Future.value(null),
        needGround ? groundBuilder(gp) : Future.value(null),
      ]);
      List<SkyImage>? images;
      GroundArtImage? groundImg;
      if (gen == _gen) {
        final layers = done[0] as List<SkyLayer>?;
        if (layers != null) images = [for (final l in layers) await _toImage(l)];
        final bake = done[1] as GroundBake?;
        if (bake != null) groundImg = await composeGround(bake, gp.pxPerM);
      }
      if (gen != _gen) {
        for (final i in images ?? const <SkyImage>[]) {
          i.img.dispose();
        }
        groundImg?.dispose();
        // вытеснены: дождаться актуального расчёта
        final cur = _pending;
        if (cur != null) await cur;
        return;
      }
      if (images != null) {
        for (final o in skyLayers) {
          o.img.dispose();
        }
        skyLayers = images;
        _skyKey = sk;
      }
      if (groundImg != null) {
        ground?.dispose();
        ground = groundImg;
        _groundKey = k;
      }
      key = k;
      this.dpr = dpr;
      ready = true;
      _pending = null;
      _pendingKey = null;
    } catch (_) {
      if (gen == _gen) {
        _pending = null;
        _pendingKey = null;
      }
      rethrow;
    }
  }

  static Future<SkyImage> _toImage(SkyLayer l) async {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(premultiplied(l.rgba), l.w, l.h, ui.PixelFormat.rgba8888, c.complete);
    return (img: await c.future, y0: l.y0, y1: l.y1);
  }
}

/// Входы запекания земли — простые значения, их можно передать в изолят.
class GroundBakeParams {
  GroundBakeParams({
    required this.pts,
    required this.seed,
    required this.kind,
    required this.water,
    required this.worldBottom,
    required this.worldWidth,
    required this.camMinX,
    required this.camMaxX,
    required this.camMinY,
    required this.pxPerM,
  });

  /// Рельеф — та же функция, что у физики берега (`Terrain`); масштаб — физические пиксели `scale × min(dpr, 2)`.
  factory GroundBakeParams.of(GameConfig cfg, String levelId, BattleCamera cam, double dpr) => GroundBakeParams(
    pts: [for (final p in Terrain(cfg).points) (x: p.x, y: p.y)],
    seed: seedOf(levelId),
    kind: cfg.shore.kind.isEmpty ? 'sand' : cfg.shore.kind,
    water: cfg.water.level,
    worldBottom: cfg.world.bottom,
    worldWidth: cfg.world.width,
    camMinX: cam.minX,
    camMaxX: cam.maxX,
    camMinY: cam.minY,
    pxPerM: cam.scale * math.min(dpr, 2.0),
  );

  final List<GroundPt> pts;
  final int seed;
  final String kind;
  final double water, worldBottom, worldWidth, camMinX, camMaxX, camMinY, pxPerM;

  GroundBake bake() => bakeGround(
    pts: pts,
    seed: seed,
    kind: kind,
    water: water,
    worldBottom: worldBottom,
    worldWidth: worldWidth,
    camMinX: camMinX,
    camMaxX: camMaxX,
    camMinY: camMinY,
    pxPerM: pxPerM,
  );
}

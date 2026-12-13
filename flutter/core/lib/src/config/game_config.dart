// Типизированный `GameConfig`: неизменяемые классы на весь `BASE_CFG` (js/config.js) после слияния
// с батареей, уровнем и профилем. `fromJson` строгий (неизвестный ключ — FormatException с путём),
// `toJson` возвращает исходную карту без потерь.

import '../data/levels.dart';
import '../physics/physics_config.dart';

/// Читатель карты с проверкой набора ключей и типов; путь — для сообщений об ошибках.
class _R {
  final String path;
  final Map<String, Object?> m;

  _R(this.path, Object? raw, Set<String> known) : m = _asMap(path, raw) {
    for (final k in m.keys) {
      if (!known.contains(k)) throw FormatException('Неизвестный ключ $path.$k');
    }
  }

  static Map<String, Object?> _asMap(String path, Object? raw) {
    if (raw is! Map) throw FormatException('$path: ожидалась карта');
    return Map<String, Object?>.from(raw);
  }

  bool has(String k) => m.containsKey(k);

  Object? _get(String k) {
    if (!m.containsKey(k)) throw FormatException('Нет ключа $path.$k');
    return m[k];
  }

  T _t<T>(String k, Object? v) {
    if (v is! T) throw FormatException('$path.$k: ожидался $T, найдено $v');
    return v;
  }

  double d(String k) => _t<num>(k, _get(k)).toDouble();
  double? dOpt(String k) => has(k) ? d(k) : null;
  int i(String k) {
    final v = _t<num>(k, _get(k));
    if (v != v.toInt()) throw FormatException('$path.$k: ожидалось целое, найдено $v');
    return v.toInt();
  }

  int? iOpt(String k) => has(k) ? i(k) : null;
  String s(String k) => _t<String>(k, _get(k));
  bool b(String k) => _t<bool>(k, _get(k));
  bool? bOpt(String k) => has(k) ? b(k) : null;

  List<double> dList(String k) => List.unmodifiable([
        for (final x in _t<List<Object?>>(k, _get(k))) _t<num>(k, x).toDouble(),
      ]);

  List<String> sList(String k) => List.unmodifiable([
        for (final x in _t<List<Object?>>(k, _get(k))) _t<String>(k, x),
      ]);

  /// Вложенный раздел: `parse(карта, путь)`.
  T sub<T>(String k, T Function(Map<String, Object?> j, String path) parse) {
    final v = _get(k);
    if (v is! Map) throw FormatException('$path.$k: ожидалась карта');
    return parse(Map<String, Object?>.from(v), '$path.$k');
  }

  /// Раздел-словарь: значение каждого ключа разбирается [parse].
  Map<String, T> dict<T>(String k, T Function(Map<String, Object?> j, String path) parse) {
    final v = _get(k);
    if (v is! Map) throw FormatException('$path.$k: ожидалась карта');
    return Map.unmodifiable({
      for (final e in v.entries)
        e.key as String: parse(
            Map<String, Object?>.from(_t<Map<Object?, Object?>>('${e.key}', e.value)), '$path.$k.${e.key}'),
    });
  }
}

class WorldConfig {
  static const _known = {'width', 'height', 'bottom', 'gravity', 'step'};
  final double width, height, bottom, gravity, step;
  const WorldConfig({
    required this.width,
    required this.height,
    required this.bottom,
    required this.gravity,
    required this.step,
  });
  factory WorldConfig.fromJson(Map<String, Object?> j, {String path = 'world'}) {
    final r = _R(path, j, _known);
    return WorldConfig(
      width: r.d('width'),
      height: r.d('height'),
      bottom: r.d('bottom'),
      gravity: r.d('gravity'),
      step: r.d('step'),
    );
  }
  Map<String, Object?> toJson() => {
        'width': width,
        'height': height,
        'bottom': bottom,
        'gravity': gravity,
        'step': step,
      };
}

class ShoreConfig {
  static const _known = {'topY', 'edgeX', 'slopeEndX', 'kind', 'profile'};
  final double topY, edgeX, slopeEndX;
  final String kind;

  /// Ломаная [[x, y], …] слева направо; `null` — берег слева по topY/edgeX/slopeEndX.
  final List<List<double>>? profile;

  /// В карте был ключ `profile` (в `BASE_CFG` он есть и равен `null`).
  final bool hasProfileKey;

  const ShoreConfig({
    required this.topY,
    required this.edgeX,
    required this.slopeEndX,
    required this.kind,
    this.profile,
    this.hasProfileKey = true,
  });
  factory ShoreConfig.fromJson(Map<String, Object?> j, {String path = 'shore'}) {
    final r = _R(path, j, _known);
    List<List<double>>? profile;
    final p = r.m['profile'];
    if (p != null) {
      if (p is! List) throw FormatException('$path.profile: ожидался список');
      profile = List.unmodifiable([
        for (final pt in p)
          List<double>.unmodifiable([
            for (final c in pt as List<Object?>) (c! as num).toDouble(),
          ]),
      ]);
    }
    return ShoreConfig(
      topY: r.d('topY'),
      edgeX: r.d('edgeX'),
      slopeEndX: r.d('slopeEndX'),
      kind: r.s('kind'),
      profile: profile,
      hasProfileKey: r.has('profile'),
    );
  }
  Map<String, Object?> toJson() => {
        'topY': topY,
        'edgeX': edgeX,
        'slopeEndX': slopeEndX,
        'kind': kind,
        if (hasProfileKey)
          'profile': profile == null
              ? null
              : [for (final pt in profile!) List<double>.of(pt)],
      };
}

class FortressConfig {
  static const _known = {'x0', 'wallCols', 'wallRows', 'towerCols', 'towerRows'};
  final double x0;
  final int wallCols, wallRows, towerCols, towerRows;
  const FortressConfig({
    required this.x0,
    required this.wallCols,
    required this.wallRows,
    required this.towerCols,
    required this.towerRows,
  });
  factory FortressConfig.fromJson(Map<String, Object?> j, {String path = 'fortress'}) {
    final r = _R(path, j, _known);
    return FortressConfig(
      x0: r.d('x0'),
      wallCols: r.i('wallCols'),
      wallRows: r.i('wallRows'),
      towerCols: r.i('towerCols'),
      towerRows: r.i('towerRows'),
    );
  }
  Map<String, Object?> toJson() => {
        'x0': x0,
        'wallCols': wallCols,
        'wallRows': wallRows,
        'towerCols': towerCols,
        'towerRows': towerRows,
      };
}

class WeatherConfig {
  static const _known = {'fog', 'wind'};
  final double fog, wind;
  const WeatherConfig({required this.fog, required this.wind});
  factory WeatherConfig.fromJson(Map<String, Object?> j, {String path = 'weather'}) {
    final r = _R(path, j, _known);
    return WeatherConfig(fog: r.d('fog'), wind: r.d('wind'));
  }
  Map<String, Object?> toJson() => {'fog': fog, 'wind': wind};
}

/// Волна воды `[амплитуда, длина, скорость]`.
class WaveCfg {
  final double amp, length, speed;
  const WaveCfg(this.amp, this.length, this.speed);
  factory WaveCfg.fromJson(Object? j, {String path = 'water.waves'}) {
    if (j is! List || j.length != 3) {
      throw FormatException('$path: ожидалась тройка [амплитуда, длина, скорость]');
    }
    return WaveCfg((j[0]! as num).toDouble(), (j[1]! as num).toDouble(),
        (j[2]! as num).toDouble());
  }
  List<double> toJson() => [amp, length, speed];
}

class WaterCfg {
  static const _known = {
    'level', 'seabedY', 'density', 'drag', 'dragX', 'angularDrag', 'waves', //
  };
  final double level, seabedY, density, drag, dragX, angularDrag;
  final List<WaveCfg> waves;
  const WaterCfg({
    required this.level,
    required this.seabedY,
    required this.density,
    required this.drag,
    required this.dragX,
    required this.angularDrag,
    required this.waves,
  });
  factory WaterCfg.fromJson(Map<String, Object?> j, {String path = 'water'}) {
    final r = _R(path, j, _known);
    final w = r.m['waves'];
    if (w is! List) throw FormatException('$path.waves: ожидался список');
    return WaterCfg(
      level: r.d('level'),
      seabedY: r.d('seabedY'),
      density: r.d('density'),
      drag: r.d('drag'),
      dragX: r.d('dragX'),
      angularDrag: r.d('angularDrag'),
      waves: List.unmodifiable([
        for (var i = 0; i < w.length; i++) WaveCfg.fromJson(w[i], path: '$path.waves[$i]'),
      ]),
    );
  }
  Map<String, Object?> toJson() => {
        'level': level,
        'seabedY': seabedY,
        'density': density,
        'drag': drag,
        'dragX': dragX,
        'angularDrag': angularDrag,
        'waves': [for (final w in waves) w.toJson()],
      };
}

class PowderStoreConfig {
  static const _known = {'start', 'capacity', 'resupplyEvery', 'resupply'};
  final int start, capacity;
  final double resupplyEvery;
  final bool resupply;
  const PowderStoreConfig({
    required this.start,
    required this.capacity,
    required this.resupplyEvery,
    required this.resupply,
  });
  factory PowderStoreConfig.fromJson(Map<String, Object?> j, {String path = 'powderStore'}) {
    final r = _R(path, j, _known);
    return PowderStoreConfig(
      start: r.i('start'),
      capacity: r.i('capacity'),
      resupplyEvery: r.d('resupplyEvery'),
      resupply: r.b('resupply'),
    );
  }
  Map<String, Object?> toJson() => {
        'start': start,
        'capacity': capacity,
        'resupplyEvery': resupplyEvery,
        'resupply': resupply,
      };
}

class AirDragConfig {
  static const _known = {'player', 'support', 'enemy'};
  final double player, support, enemy;
  const AirDragConfig({required this.player, required this.support, required this.enemy});
  factory AirDragConfig.fromJson(Map<String, Object?> j, {String path = 'airDrag'}) {
    final r = _R(path, j, _known);
    return AirDragConfig(player: r.d('player'), support: r.d('support'), enemy: r.d('enemy'));
  }
  Map<String, Object?> toJson() => {'player': player, 'support': support, 'enemy': enemy};
}

class BallTypeConfig {
  static const _known = {
    'name', 'radius', 'density', 'damage', 'hullDamage', 'leakChance', 'speedMul', //
    'dragMul', 'spread', 'speedSpread', 'reload', 'color', 'ignite', 'explosive', 'shard',
  };
  final String name;
  final double radius, density, damage, hullDamage, speedMul, dragMul;
  final double spread, speedSpread, reload;
  final String color;
  final double? leakChance;
  final bool? ignite, explosive, shard;
  const BallTypeConfig({
    required this.name,
    required this.radius,
    required this.density,
    required this.damage,
    required this.hullDamage,
    required this.speedMul,
    required this.dragMul,
    required this.spread,
    required this.speedSpread,
    required this.reload,
    required this.color,
    this.leakChance,
    this.ignite,
    this.explosive,
    this.shard,
  });
  factory BallTypeConfig.fromJson(Map<String, Object?> j, {String path = 'balls.?'}) {
    final r = _R(path, j, _known);
    return BallTypeConfig(
      name: r.s('name'),
      radius: r.d('radius'),
      density: r.d('density'),
      damage: r.d('damage'),
      hullDamage: r.d('hullDamage'),
      speedMul: r.d('speedMul'),
      dragMul: r.d('dragMul'),
      spread: r.d('spread'),
      speedSpread: r.d('speedSpread'),
      reload: r.d('reload'),
      color: r.s('color'),
      leakChance: r.dOpt('leakChance'),
      ignite: r.bOpt('ignite'),
      explosive: r.bOpt('explosive'),
      shard: r.bOpt('shard'),
    );
  }
  Map<String, Object?> toJson() => {
        'name': name,
        'radius': radius,
        'density': density,
        'damage': damage,
        'hullDamage': hullDamage,
        if (leakChance != null) 'leakChance': leakChance,
        'speedMul': speedMul,
        'dragMul': dragMul,
        'spread': spread,
        'speedSpread': speedSpread,
        'reload': reload,
        'color': color,
        if (ignite != null) 'ignite': ignite,
        if (explosive != null) 'explosive': explosive,
        if (shard != null) 'shard': shard,
      };
}

class BrickMaterialCfg {
  static const _known = {'w', 'h', 'density', 'hp', 'friction', 'color'};
  final double w, h, density, hp, friction;
  final List<double> color;
  const BrickMaterialCfg({
    required this.w,
    required this.h,
    required this.density,
    required this.hp,
    required this.friction,
    required this.color,
  });
  factory BrickMaterialCfg.fromJson(Map<String, Object?> j, {String path = 'brick.?'}) {
    final r = _R(path, j, _known);
    return BrickMaterialCfg(
      w: r.d('w'),
      h: r.d('h'),
      density: r.d('density'),
      hp: r.d('hp'),
      friction: r.d('friction'),
      color: r.dList('color'),
    );
  }
  Map<String, Object?> toJson() => {
        'w': w,
        'h': h,
        'density': density,
        'hp': hp,
        'friction': friction,
        'color': List<double>.of(color),
      };
}

class ShockwaveConfig {
  static const _known = {'radiusPerSqrtJ', 'maxRadius', 'breakChance'};
  final double radiusPerSqrtJ, maxRadius, breakChance;
  const ShockwaveConfig({
    required this.radiusPerSqrtJ,
    required this.maxRadius,
    required this.breakChance,
  });
  factory ShockwaveConfig.fromJson(Map<String, Object?> j, {String path = 'brick.shockwave'}) {
    final r = _R(path, j, _known);
    return ShockwaveConfig(
      radiusPerSqrtJ: r.d('radiusPerSqrtJ'),
      maxRadius: r.d('maxRadius'),
      breakChance: r.d('breakChance'),
    );
  }
  Map<String, Object?> toJson() => {
        'radiusPerSqrtJ': radiusPerSqrtJ,
        'maxRadius': maxRadius,
        'breakChance': breakChance,
      };
}

class BrickCfg {
  static const _known = {
    'stone', 'wood', 'jointBreakForce', 'jointBreakTorque', 'damagePerJoule', //
    'minImpactSpeed', 'shockwave',
  };
  final BrickMaterialCfg stone, wood;
  final double jointBreakForce, jointBreakTorque, damagePerJoule, minImpactSpeed;
  final ShockwaveConfig shockwave;
  const BrickCfg({
    required this.stone,
    required this.wood,
    required this.jointBreakForce,
    required this.jointBreakTorque,
    required this.damagePerJoule,
    required this.minImpactSpeed,
    required this.shockwave,
  });
  factory BrickCfg.fromJson(Map<String, Object?> j, {String path = 'brick'}) {
    final r = _R(path, j, _known);
    return BrickCfg(
      stone: r.sub('stone', (m, p) => BrickMaterialCfg.fromJson(m, path: p)),
      wood: r.sub('wood', (m, p) => BrickMaterialCfg.fromJson(m, path: p)),
      jointBreakForce: r.d('jointBreakForce'),
      jointBreakTorque: r.d('jointBreakTorque'),
      damagePerJoule: r.d('damagePerJoule'),
      minImpactSpeed: r.d('minImpactSpeed'),
      shockwave: r.sub('shockwave', (m, p) => ShockwaveConfig.fromJson(m, path: p)),
    );
  }
  Map<String, Object?> toJson() => {
        'stone': stone.toJson(),
        'wood': wood.toJson(),
        'jointBreakForce': jointBreakForce,
        'jointBreakTorque': jointBreakTorque,
        'damagePerJoule': damagePerJoule,
        'minImpactSpeed': minImpactSpeed,
        'shockwave': shockwave.toJson(),
      };
}

class PlayerCannonConfig {
  static const _known = {
    'x', 'hp', 'minAngle', 'maxAngle', 'turnSpeed', 'barrelLength', 'repairTime', //
    'spread', 'speedSpread', 'trajectoryPreview',
  };
  final double x, hp, minAngle, maxAngle, turnSpeed, barrelLength, repairTime;
  final double spread, speedSpread, trajectoryPreview;
  const PlayerCannonConfig({
    required this.x,
    required this.hp,
    required this.minAngle,
    required this.maxAngle,
    required this.turnSpeed,
    required this.barrelLength,
    required this.repairTime,
    required this.spread,
    required this.speedSpread,
    required this.trajectoryPreview,
  });
  factory PlayerCannonConfig.fromJson(Map<String, Object?> j, {String path = 'playerCannon'}) {
    final r = _R(path, j, _known);
    return PlayerCannonConfig(
      x: r.d('x'),
      hp: r.d('hp'),
      minAngle: r.d('minAngle'),
      maxAngle: r.d('maxAngle'),
      turnSpeed: r.d('turnSpeed'),
      barrelLength: r.d('barrelLength'),
      repairTime: r.d('repairTime'),
      spread: r.d('spread'),
      speedSpread: r.d('speedSpread'),
      trajectoryPreview: r.d('trajectoryPreview'),
    );
  }
  Map<String, Object?> toJson() => {
        'x': x,
        'hp': hp,
        'minAngle': minAngle,
        'maxAngle': maxAngle,
        'turnSpeed': turnSpeed,
        'barrelLength': barrelLength,
        'repairTime': repairTime,
        'spread': spread,
        'speedSpread': speedSpread,
        'trajectoryPreview': trajectoryPreview,
      };
}

class FlagpoleConfig {
  static const _known = {'x', 'top', 'flagW'};
  final double x, top, flagW;
  const FlagpoleConfig({required this.x, required this.top, required this.flagW});
  factory FlagpoleConfig.fromJson(Map<String, Object?> j, {String path = 'flagpole'}) {
    final r = _R(path, j, _known);
    return FlagpoleConfig(x: r.d('x'), top: r.d('top'), flagW: r.d('flagW'));
  }
  Map<String, Object?> toJson() => {'x': x, 'top': top, 'flagW': flagW};
}

class FortGunsConfig {
  static const _known = {
    'count', 'spot', 'reload', 'ball', 'aimError', 'leadTarget', 'maxRange', //
    'aimTime', 'barrelLength', 'fallTilt', 'fallDrop', 'hitChance',
  };
  final int count;

  /// `'wall'` | `'tower'`; ставит `applyModifiers`.
  final String spot;
  final String ball;
  final bool leadTarget;
  final double reload, aimError, maxRange, aimTime, barrelLength, fallTilt, fallDrop, hitChance;
  const FortGunsConfig({
    required this.count,
    required this.spot,
    required this.reload,
    required this.ball,
    required this.aimError,
    required this.leadTarget,
    required this.maxRange,
    required this.aimTime,
    required this.barrelLength,
    required this.fallTilt,
    required this.fallDrop,
    required this.hitChance,
  });
  factory FortGunsConfig.fromJson(Map<String, Object?> j, {String path = 'fortGuns'}) {
    final r = _R(path, j, _known);
    return FortGunsConfig(
      count: r.i('count'),
      spot: r.s('spot'),
      reload: r.d('reload'),
      ball: r.s('ball'),
      aimError: r.d('aimError'),
      leadTarget: r.b('leadTarget'),
      maxRange: r.d('maxRange'),
      aimTime: r.d('aimTime'),
      barrelLength: r.d('barrelLength'),
      fallTilt: r.d('fallTilt'),
      fallDrop: r.d('fallDrop'),
      hitChance: r.d('hitChance'),
    );
  }
  Map<String, Object?> toJson() => {
        'count': count,
        'spot': spot,
        'reload': reload,
        'ball': ball,
        'aimError': aimError,
        'leadTarget': leadTarget,
        'maxRange': maxRange,
        'aimTime': aimTime,
        'barrelLength': barrelLength,
        'fallTilt': fallTilt,
        'fallDrop': fallDrop,
        'hitChance': hitChance,
      };
}

class MastConfig {
  static const _known = {'x', 'h'};
  final double x, h;
  const MastConfig({required this.x, required this.h});
  factory MastConfig.fromJson(Map<String, Object?> j, {String path = 'mast'}) {
    final r = _R(path, j, _known);
    return MastConfig(x: r.d('x'), h: r.d('h'));
  }
  Map<String, Object?> toJson() => {'x': x, 'h': h};
}

class WheelConfig {
  static const _known = {'x', 'r', 'y'};
  final double x, r, y;
  const WheelConfig({required this.x, required this.r, required this.y});
  factory WheelConfig.fromJson(Map<String, Object?> j, {String path = 'wheel'}) {
    final rd = _R(path, j, _known);
    return WheelConfig(x: rd.d('x'), r: rd.d('r'), y: rd.d('y'));
  }
  Map<String, Object?> toJson() => {'x': x, 'r': r, 'y': y};
}

class FunnelConfig {
  static const _known = {'x', 'h', 'w'};
  final double x, h, w;
  const FunnelConfig({required this.x, required this.h, required this.w});
  factory FunnelConfig.fromJson(Map<String, Object?> j, {String path = 'funnel'}) {
    final r = _R(path, j, _known);
    return FunnelConfig(x: r.d('x'), h: r.d('h'), w: r.d('w'));
  }
  Map<String, Object?> toJson() => {'x': x, 'h': h, 'w': w};
}

class ShipTypeConfig {
  static const _known = {
    'name', 'hp', 'scale', 'hullDensity', 'speed', 'fireDelay', 'aimError', 'cannons', //
    'crew', 'masts', 'decor', 'wheel', 'funnel', 'shieldCols', 'shieldRows', 'rout',
    'playerMount', 'supportMount',
  };
  final String name;
  final double hp, scale, hullDensity, speed, aimError;
  final List<double> fireDelay, cannons;
  final int crew;
  final List<MastConfig> masts;
  final List<String> decor;
  final WheelConfig? wheel;
  final FunnelConfig? funnel;
  final int? shieldCols, shieldRows;
  final bool? rout;
  final double? playerMount, supportMount;
  const ShipTypeConfig({
    required this.name,
    required this.hp,
    required this.scale,
    required this.hullDensity,
    required this.speed,
    required this.fireDelay,
    required this.aimError,
    required this.cannons,
    required this.crew,
    required this.masts,
    required this.decor,
    this.wheel,
    this.funnel,
    this.shieldCols,
    this.shieldRows,
    this.rout,
    this.playerMount,
    this.supportMount,
  });
  factory ShipTypeConfig.fromJson(Map<String, Object?> j, {String path = 'ships.?'}) {
    final r = _R(path, j, _known);
    final masts = r.m['masts'];
    if (masts is! List) throw FormatException('$path.masts: ожидался список');
    return ShipTypeConfig(
      name: r.s('name'),
      hp: r.d('hp'),
      scale: r.d('scale'),
      hullDensity: r.d('hullDensity'),
      speed: r.d('speed'),
      fireDelay: r.dList('fireDelay'),
      aimError: r.d('aimError'),
      cannons: r.dList('cannons'),
      crew: r.i('crew'),
      masts: List.unmodifiable([
        for (var i = 0; i < masts.length; i++)
          MastConfig.fromJson(Map<String, Object?>.from(masts[i]! as Map),
              path: '$path.masts[$i]'),
      ]),
      decor: r.sList('decor'),
      wheel: r.has('wheel') ? r.sub('wheel', (m, p) => WheelConfig.fromJson(m, path: p)) : null,
      funnel:
          r.has('funnel') ? r.sub('funnel', (m, p) => FunnelConfig.fromJson(m, path: p)) : null,
      shieldCols: r.iOpt('shieldCols'),
      shieldRows: r.iOpt('shieldRows'),
      rout: r.bOpt('rout'),
      playerMount: r.dOpt('playerMount'),
      supportMount: r.dOpt('supportMount'),
    );
  }
  Map<String, Object?> toJson() => {
        'name': name,
        'hp': hp,
        'scale': scale,
        'hullDensity': hullDensity,
        'speed': speed,
        'fireDelay': List<double>.of(fireDelay),
        'aimError': aimError,
        'cannons': List<double>.of(cannons),
        'crew': crew,
        'masts': [for (final m in masts) m.toJson()],
        'decor': List<String>.of(decor),
        if (wheel != null) 'wheel': wheel!.toJson(),
        if (funnel != null) 'funnel': funnel!.toJson(),
        if (shieldCols != null) 'shieldCols': shieldCols,
        if (shieldRows != null) 'shieldRows': shieldRows,
        if (rout != null) 'rout': rout,
        if (playerMount != null) 'playerMount': playerMount,
        if (supportMount != null) 'supportMount': supportMount,
      };
}

class CrewLossConfig {
  static const _known = {'hit', 'blast', 'fire'};
  final double hit, blast, fire;
  const CrewLossConfig({required this.hit, required this.blast, required this.fire});
  factory CrewLossConfig.fromJson(Map<String, Object?> j, {String path = 'ships.crewLoss'}) {
    final r = _R(path, j, _known);
    return CrewLossConfig(hit: r.d('hit'), blast: r.d('blast'), fire: r.d('fire'));
  }
  Map<String, Object?> toJson() => {'hit': hit, 'blast': blast, 'fire': fire};
}

class RoutConfig {
  static const _known = {'hp', 'men'};
  final double hp, men;
  const RoutConfig({required this.hp, required this.men});
  factory RoutConfig.fromJson(Map<String, Object?> j, {String path = 'ships.rout'}) {
    final r = _R(path, j, _known);
    return RoutConfig(hp: r.d('hp'), men: r.d('men'));
  }
  Map<String, Object?> toJson() => {'hp': hp, 'men': men};
}

class JettisonConfig {
  static const _known = {'time', 'fade', 'minMass'};
  final double time, fade, minMass;
  const JettisonConfig({required this.time, required this.fade, required this.minMass});
  factory JettisonConfig.fromJson(Map<String, Object?> j, {String path = 'ships.jettison'}) {
    final r = _R(path, j, _known);
    return JettisonConfig(time: r.d('time'), fade: r.d('fade'), minMass: r.d('minMass'));
  }
  Map<String, Object?> toJson() => {'time': time, 'fade': fade, 'minMass': minMass};
}

class ShipsConfig {
  static const _known = {
    'aimToFire', 'highArcMax', 'damagePerJoule', 'gunHp', 'gunDamagePerJoule', //
    'repairMultiplier', 'mastHitChance', 'mastSections', 'mastWidth', 'gunHitChance',
    'mastBrokenSpeed', 'wheelHp', 'wheelHitChance', 'propulsionLoss', 'crewMin',
    'crewLoss', 'rout', 'lostOffset', 'shellPower', 'jettison',
  };

  /// Типы кораблей по ключам (запись с ключами `hp` и `scale`): `sloop`, `frigate`, …
  final Map<String, ShipTypeConfig> types;
  final double aimToFire, highArcMax, damagePerJoule, gunHp, gunDamagePerJoule;
  final double repairMultiplier, mastHitChance, gunHitChance, mastBrokenSpeed;
  final double wheelHp, wheelHitChance, propulsionLoss, crewMin, lostOffset, shellPower;
  final List<double> mastSections, mastWidth;
  final CrewLossConfig crewLoss;
  final RoutConfig rout;
  final JettisonConfig jettison;
  const ShipsConfig({
    required this.types,
    required this.aimToFire,
    required this.highArcMax,
    required this.damagePerJoule,
    required this.gunHp,
    required this.gunDamagePerJoule,
    required this.repairMultiplier,
    required this.mastHitChance,
    required this.mastSections,
    required this.mastWidth,
    required this.gunHitChance,
    required this.mastBrokenSpeed,
    required this.wheelHp,
    required this.wheelHitChance,
    required this.propulsionLoss,
    required this.crewMin,
    required this.crewLoss,
    required this.rout,
    required this.lostOffset,
    required this.shellPower,
    required this.jettison,
  });
  static bool _isType(Object? v) => v is Map && v.containsKey('hp') && v.containsKey('scale');
  factory ShipsConfig.fromJson(Map<String, Object?> j, {String path = 'ships'}) {
    final typeKeys = [
      for (final e in j.entries)
        if (_isType(e.value)) e.key,
    ];
    final r = _R(path, {
      for (final e in j.entries)
        if (!typeKeys.contains(e.key)) e.key: e.value,
    }, _known);
    return ShipsConfig(
      types: Map.unmodifiable({
        for (final k in typeKeys)
          k: ShipTypeConfig.fromJson(Map<String, Object?>.from(j[k]! as Map), path: '$path.$k'),
      }),
      aimToFire: r.d('aimToFire'),
      highArcMax: r.d('highArcMax'),
      damagePerJoule: r.d('damagePerJoule'),
      gunHp: r.d('gunHp'),
      gunDamagePerJoule: r.d('gunDamagePerJoule'),
      repairMultiplier: r.d('repairMultiplier'),
      mastHitChance: r.d('mastHitChance'),
      mastSections: r.dList('mastSections'),
      mastWidth: r.dList('mastWidth'),
      gunHitChance: r.d('gunHitChance'),
      mastBrokenSpeed: r.d('mastBrokenSpeed'),
      wheelHp: r.d('wheelHp'),
      wheelHitChance: r.d('wheelHitChance'),
      propulsionLoss: r.d('propulsionLoss'),
      crewMin: r.d('crewMin'),
      crewLoss: r.sub('crewLoss', (m, p) => CrewLossConfig.fromJson(m, path: p)),
      rout: r.sub('rout', (m, p) => RoutConfig.fromJson(m, path: p)),
      lostOffset: r.d('lostOffset'),
      shellPower: r.d('shellPower'),
      jettison: r.sub('jettison', (m, p) => JettisonConfig.fromJson(m, path: p)),
    );
  }
  Map<String, Object?> toJson() => {
        for (final e in types.entries) e.key: e.value.toJson(),
        'aimToFire': aimToFire,
        'highArcMax': highArcMax,
        'damagePerJoule': damagePerJoule,
        'gunHp': gunHp,
        'gunDamagePerJoule': gunDamagePerJoule,
        'repairMultiplier': repairMultiplier,
        'mastHitChance': mastHitChance,
        'mastSections': List<double>.of(mastSections),
        'mastWidth': List<double>.of(mastWidth),
        'gunHitChance': gunHitChance,
        'mastBrokenSpeed': mastBrokenSpeed,
        'wheelHp': wheelHp,
        'wheelHitChance': wheelHitChance,
        'propulsionLoss': propulsionLoss,
        'crewMin': crewMin,
        'crewLoss': crewLoss.toJson(),
        'rout': rout.toJson(),
        'lostOffset': lostOffset,
        'shellPower': shellPower,
        'jettison': jettison.toJson(),
      };
}

class FloodDeckConfig {
  static const _known = {'open', 'shed'};
  final double open, shed;
  const FloodDeckConfig({required this.open, required this.shed});
  factory FloodDeckConfig.fromJson(Map<String, Object?> j, {String path = 'flood.deck'}) {
    final r = _R(path, j, _known);
    return FloodDeckConfig(open: r.d('open'), shed: r.d('shed'));
  }
  Map<String, Object?> toJson() => {'open': open, 'shed': shed};
}

class FloodLeakConfig {
  static const _known = {
    'band', 'chance', 'inflow', 'refDepth', 'maxMul', 'patchTime', 'max', //
  };
  final double band, chance, inflow, refDepth, maxMul, patchTime;
  final int max;
  const FloodLeakConfig({
    required this.band,
    required this.chance,
    required this.inflow,
    required this.refDepth,
    required this.maxMul,
    required this.patchTime,
    required this.max,
  });
  factory FloodLeakConfig.fromJson(Map<String, Object?> j, {String path = 'flood.leak'}) {
    final r = _R(path, j, _known);
    return FloodLeakConfig(
      band: r.d('band'),
      chance: r.d('chance'),
      inflow: r.d('inflow'),
      refDepth: r.d('refDepth'),
      maxMul: r.d('maxMul'),
      patchTime: r.d('patchTime'),
      max: r.i('max'),
    );
  }
  Map<String, Object?> toJson() => {
        'band': band,
        'chance': chance,
        'inflow': inflow,
        'refDepth': refDepth,
        'maxMul': maxMul,
        'patchTime': patchTime,
        'max': max,
      };
}

class FloodWreckConfig {
  static const _known = {'holes', 'flowMul'};
  final int holes;
  final double flowMul;
  const FloodWreckConfig({required this.holes, required this.flowMul});
  factory FloodWreckConfig.fromJson(Map<String, Object?> j, {String path = 'flood.wreck'}) {
    final r = _R(path, j, _known);
    return FloodWreckConfig(holes: r.i('holes'), flowMul: r.d('flowMul'));
  }
  Map<String, Object?> toJson() => {'holes': holes, 'flowMul': flowMul};
}

class FloodConfig {
  static const _known = {
    'inflowRate', 'maxInflow', 'deck', 'slosh', 'pumpFraction', 'sinkFraction', //
    'leak', 'wreck',
  };
  final double inflowRate, maxInflow, slosh, pumpFraction, sinkFraction;
  final FloodDeckConfig deck;
  final FloodLeakConfig leak;
  final FloodWreckConfig wreck;
  const FloodConfig({
    required this.inflowRate,
    required this.maxInflow,
    required this.deck,
    required this.slosh,
    required this.pumpFraction,
    required this.sinkFraction,
    required this.leak,
    required this.wreck,
  });
  factory FloodConfig.fromJson(Map<String, Object?> j, {String path = 'flood'}) {
    final r = _R(path, j, _known);
    return FloodConfig(
      inflowRate: r.d('inflowRate'),
      maxInflow: r.d('maxInflow'),
      deck: r.sub('deck', (m, p) => FloodDeckConfig.fromJson(m, path: p)),
      slosh: r.d('slosh'),
      pumpFraction: r.d('pumpFraction'),
      sinkFraction: r.d('sinkFraction'),
      leak: r.sub('leak', (m, p) => FloodLeakConfig.fromJson(m, path: p)),
      wreck: r.sub('wreck', (m, p) => FloodWreckConfig.fromJson(m, path: p)),
    );
  }
  Map<String, Object?> toJson() => {
        'inflowRate': inflowRate,
        'maxInflow': maxInflow,
        'deck': deck.toJson(),
        'slosh': slosh,
        'pumpFraction': pumpFraction,
        'sinkFraction': sinkFraction,
        'leak': leak.toJson(),
        'wreck': wreck.toJson(),
      };
}

class FireConfig {
  static const _known = {
    'ignite', 'growth', 'extinguish', 'burnDps', 'burnBrick', 'radius', 'holdFeed', //
    'heatTime', 'maxFires',
  };
  final double ignite, growth, extinguish, burnDps, burnBrick, radius, holdFeed, heatTime;
  final int maxFires;
  const FireConfig({
    required this.ignite,
    required this.growth,
    required this.extinguish,
    required this.burnDps,
    required this.burnBrick,
    required this.radius,
    required this.holdFeed,
    required this.heatTime,
    required this.maxFires,
  });
  factory FireConfig.fromJson(Map<String, Object?> j, {String path = 'fire'}) {
    final r = _R(path, j, _known);
    return FireConfig(
      ignite: r.d('ignite'),
      growth: r.d('growth'),
      extinguish: r.d('extinguish'),
      burnDps: r.d('burnDps'),
      burnBrick: r.d('burnBrick'),
      radius: r.d('radius'),
      holdFeed: r.d('holdFeed'),
      heatTime: r.d('heatTime'),
      maxFires: r.i('maxFires'),
    );
  }
  Map<String, Object?> toJson() => {
        'ignite': ignite,
        'growth': growth,
        'extinguish': extinguish,
        'burnDps': burnDps,
        'burnBrick': burnBrick,
        'radius': radius,
        'holdFeed': holdFeed,
        'heatTime': heatTime,
        'maxFires': maxFires,
      };
}

class SplintersConfig {
  static const _known = {'max', 'floatShare', 'life', 'sinkSpeed'};
  final int max;
  final double floatShare, sinkSpeed;
  final List<double> life;
  const SplintersConfig({
    required this.max,
    required this.floatShare,
    required this.life,
    required this.sinkSpeed,
  });
  factory SplintersConfig.fromJson(Map<String, Object?> j, {String path = 'splinters'}) {
    final r = _R(path, j, _known);
    return SplintersConfig(
      max: r.i('max'),
      floatShare: r.d('floatShare'),
      life: r.dList('life'),
      sinkSpeed: r.d('sinkSpeed'),
    );
  }
  Map<String, Object?> toJson() => {
        'max': max,
        'floatShare': floatShare,
        'life': List<double>.of(life),
        'sinkSpeed': sinkSpeed,
      };
}

class BlastConfig {
  static const _known = {
    'delay', 'shardAngles', 'shardMass', 'shardSpeed', 'shardSpeedWater', 'radius', //
    'hull', 'gun', 'brick', 'joints', 'impulse',
  };
  final double delay, shardMass, shardSpeed, shardSpeedWater, radius;
  final double hull, gun, brick, joints, impulse;
  final List<double> shardAngles;
  const BlastConfig({
    required this.delay,
    required this.shardAngles,
    required this.shardMass,
    required this.shardSpeed,
    required this.shardSpeedWater,
    required this.radius,
    required this.hull,
    required this.gun,
    required this.brick,
    required this.joints,
    required this.impulse,
  });
  factory BlastConfig.fromJson(Map<String, Object?> j, {String path = 'blast'}) {
    final r = _R(path, j, _known);
    return BlastConfig(
      delay: r.d('delay'),
      shardAngles: r.dList('shardAngles'),
      shardMass: r.d('shardMass'),
      shardSpeed: r.d('shardSpeed'),
      shardSpeedWater: r.d('shardSpeedWater'),
      radius: r.d('radius'),
      hull: r.d('hull'),
      gun: r.d('gun'),
      brick: r.d('brick'),
      joints: r.d('joints'),
      impulse: r.d('impulse'),
    );
  }
  Map<String, Object?> toJson() => {
        'delay': delay,
        'shardAngles': List<double>.of(shardAngles),
        'shardMass': shardMass,
        'shardSpeed': shardSpeed,
        'shardSpeedWater': shardSpeedWater,
        'radius': radius,
        'hull': hull,
        'gun': gun,
        'brick': brick,
        'joints': joints,
        'impulse': impulse,
      };
}

class RampartConfig {
  static const _known = {'level', 'heights', 'width', 'fascines'};
  final int level, fascines;
  final List<double> heights;
  final double width;
  const RampartConfig({
    required this.level,
    required this.heights,
    required this.width,
    required this.fascines,
  });
  factory RampartConfig.fromJson(Map<String, Object?> j, {String path = 'rampart'}) {
    final r = _R(path, j, _known);
    return RampartConfig(
      level: r.i('level'),
      heights: r.dList('heights'),
      width: r.d('width'),
      fascines: r.i('fascines'),
    );
  }
  Map<String, Object?> toJson() => {
        'level': level,
        'heights': List<double>.of(heights),
        'width': width,
        'fascines': fascines,
      };
}

class EconomyConfig {
  static const _known = {'shipReward', 'starReward'};
  final Map<String, double> shipReward;
  final double starReward;
  const EconomyConfig({required this.shipReward, required this.starReward});
  factory EconomyConfig.fromJson(Map<String, Object?> j, {String path = 'economy'}) {
    final r = _R(path, j, _known);
    final sr = r.m['shipReward'];
    if (sr is! Map) throw FormatException('$path.shipReward: ожидалась карта');
    return EconomyConfig(
      shipReward: Map.unmodifiable({
        for (final e in sr.entries) e.key as String: (e.value! as num).toDouble(),
      }),
      starReward: r.d('starReward'),
    );
  }
  Map<String, Object?> toJson() => {
        'shipReward': Map<String, double>.of(shipReward),
        'starReward': starReward,
      };
}

class LoseConfig {
  static const _known = {'fortressMinIntegrity'};
  final double fortressMinIntegrity;
  const LoseConfig({required this.fortressMinIntegrity});
  factory LoseConfig.fromJson(Map<String, Object?> j, {String path = 'lose'}) {
    final r = _R(path, j, _known);
    return LoseConfig(fortressMinIntegrity: r.d('fortressMinIntegrity'));
  }
  Map<String, Object?> toJson() => {'fortressMinIntegrity': fortressMinIntegrity};
}

/// Конфигурация боя целиком: база + батарея + уровень + профиль (`CFG` в вебе).
class GameConfig {
  static const _known = {
    'world', 'shore', 'fortress', 'scene', 'allies', 'weather', 'water', 'powderStore', //
    'powderSpeed', 'airDrag', 'balls', 'brick', 'playerCannon', 'flagpole', 'fortGuns',
    'ships', 'flood', 'fire', 'splinters', 'blast', 'rampart', 'ammo', 'ammoGift',
    'economy', 'lose', 'fleet', 'win',
  };

  final WorldConfig world;
  final ShoreConfig shore;
  final FortressConfig fortress;

  /// `'shore'` | `'harbour'`.
  final String scene;
  final List<AllyDef> allies;
  final WeatherConfig weather;
  final WaterCfg water;
  final PowderStoreConfig powderStore;

  /// Скорость ядра по числу мешков (индекс 0 не используется).
  final List<double> powderSpeed;
  final AirDragConfig airDrag;
  final Map<String, BallTypeConfig> balls;
  final BrickCfg brick;
  final PlayerCannonConfig playerCannon;
  final FlagpoleConfig flagpole;
  final FortGunsConfig fortGuns;
  final ShipsConfig ships;
  final FloodConfig flood;
  final FireConfig fire;
  final SplintersConfig splinters;
  final BlastConfig blast;
  final RampartConfig rampart;

  /// Запас покупных ядер на бой (с выданными уровнем), по типам.
  final Map<String, int> ammo;

  /// Выданное уровнем (бесплатное); ключа нет, пока не прошёл `applyModifiers`.
  final Map<String, int>? ammoGift;
  final EconomyConfig economy;
  final LoseConfig lose;
  final List<FleetEntry> fleet;
  final WinRule win;

  const GameConfig({
    required this.world,
    required this.shore,
    required this.fortress,
    required this.scene,
    required this.allies,
    required this.weather,
    required this.water,
    required this.powderStore,
    required this.powderSpeed,
    required this.airDrag,
    required this.balls,
    required this.brick,
    required this.playerCannon,
    required this.flagpole,
    required this.fortGuns,
    required this.ships,
    required this.flood,
    required this.fire,
    required this.splinters,
    required this.blast,
    required this.rampart,
    required this.ammo,
    this.ammoGift,
    required this.economy,
    required this.lose,
    required this.fleet,
    required this.win,
  });

  static Map<String, int> _intMap(_R r, String k) {
    final v = r.m[k];
    if (v is! Map) throw FormatException('${r.path}.$k: ожидалась карта');
    return Map.unmodifiable({
      for (final e in v.entries) e.key as String: (e.value! as num).toInt(),
    });
  }

  factory GameConfig.fromJson(Map<String, Object?> j) {
    final r = _R('cfg', j, _known);
    final allies = r.m['allies'];
    if (allies is! List) throw const FormatException('cfg.allies: ожидался список');
    final fleet = r.m['fleet'];
    if (fleet is! List) throw const FormatException('cfg.fleet: ожидался список');
    return GameConfig(
      world: r.sub('world', (m, p) => WorldConfig.fromJson(m, path: p)),
      shore: r.sub('shore', (m, p) => ShoreConfig.fromJson(m, path: p)),
      fortress: r.sub('fortress', (m, p) => FortressConfig.fromJson(m, path: p)),
      scene: r.s('scene'),
      allies: List.unmodifiable([
        for (final a in allies) AllyDef.fromJson(Map<String, Object?>.from(a! as Map)),
      ]),
      weather: r.sub('weather', (m, p) => WeatherConfig.fromJson(m, path: p)),
      water: r.sub('water', (m, p) => WaterCfg.fromJson(m, path: p)),
      powderStore: r.sub('powderStore', (m, p) => PowderStoreConfig.fromJson(m, path: p)),
      powderSpeed: r.dList('powderSpeed'),
      airDrag: r.sub('airDrag', (m, p) => AirDragConfig.fromJson(m, path: p)),
      balls: r.dict('balls', (m, p) => BallTypeConfig.fromJson(m, path: p)),
      brick: r.sub('brick', (m, p) => BrickCfg.fromJson(m, path: p)),
      playerCannon: r.sub('playerCannon', (m, p) => PlayerCannonConfig.fromJson(m, path: p)),
      flagpole: r.sub('flagpole', (m, p) => FlagpoleConfig.fromJson(m, path: p)),
      fortGuns: r.sub('fortGuns', (m, p) => FortGunsConfig.fromJson(m, path: p)),
      ships: r.sub('ships', (m, p) => ShipsConfig.fromJson(m, path: p)),
      flood: r.sub('flood', (m, p) => FloodConfig.fromJson(m, path: p)),
      fire: r.sub('fire', (m, p) => FireConfig.fromJson(m, path: p)),
      splinters: r.sub('splinters', (m, p) => SplintersConfig.fromJson(m, path: p)),
      blast: r.sub('blast', (m, p) => BlastConfig.fromJson(m, path: p)),
      rampart: r.sub('rampart', (m, p) => RampartConfig.fromJson(m, path: p)),
      ammo: _intMap(r, 'ammo'),
      ammoGift: r.has('ammoGift') ? _intMap(r, 'ammoGift') : null,
      economy: r.sub('economy', (m, p) => EconomyConfig.fromJson(m, path: p)),
      lose: r.sub('lose', (m, p) => LoseConfig.fromJson(m, path: p)),
      fleet: List.unmodifiable([
        for (final e in fleet) FleetEntry.fromJson(Map<String, Object?>.from(e! as Map)),
      ]),
      win: r.sub('win', (m, p) => WinRule.fromJson(m)),
    );
  }

  Map<String, Object?> toJson() => {
        'world': world.toJson(),
        'shore': shore.toJson(),
        'fortress': fortress.toJson(),
        'scene': scene,
        'allies': [for (final a in allies) a.toJson()],
        'weather': weather.toJson(),
        'water': water.toJson(),
        'powderStore': powderStore.toJson(),
        'powderSpeed': List<double>.of(powderSpeed),
        'airDrag': airDrag.toJson(),
        'balls': {for (final e in balls.entries) e.key: e.value.toJson()},
        'brick': brick.toJson(),
        'playerCannon': playerCannon.toJson(),
        'flagpole': flagpole.toJson(),
        'fortGuns': fortGuns.toJson(),
        'ships': ships.toJson(),
        'flood': flood.toJson(),
        'fire': fire.toJson(),
        'splinters': splinters.toJson(),
        'blast': blast.toJson(),
        'rampart': rampart.toJson(),
        'ammo': Map<String, int>.of(ammo),
        if (ammoGift != null) 'ammoGift': Map<String, int>.of(ammoGift!),
        'economy': economy.toJson(),
        'lose': lose.toJson(),
        'fleet': [for (final e in fleet) e.toJson()],
        'win': win.toJson(),
      };
}

/// Конфигурация физики этапа 0 из `world.gravity`, `water` и `brick`.
PhysicsConfig physicsConfigOf(GameConfig c) {
  BrickMaterial mat(BrickMaterialCfg m) => BrickMaterial(
      w: m.w, h: m.h, density: m.density, hp: m.hp, friction: m.friction);
  return PhysicsConfig(
    gravity: c.world.gravity,
    water: WaterConfig(
      level: c.water.level,
      seabedY: c.water.seabedY,
      density: c.water.density,
      drag: c.water.drag,
      dragX: c.water.dragX,
      angularDrag: c.water.angularDrag,
      waves: [for (final w in c.water.waves) Wave(w.amp, w.length, w.speed)],
    ),
    brick: BrickConfig(
      stone: mat(c.brick.stone),
      wood: mat(c.brick.wood),
      jointBreakForce: c.brick.jointBreakForce,
      jointBreakTorque: c.brick.jointBreakTorque,
    ),
  );
}

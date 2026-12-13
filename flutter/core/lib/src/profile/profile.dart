// Профиль игрока, сохранения и мастерская: перенос `Profile` из js/profile.js.
// Данные — JSON-карта в том же формате, что в localStorage веба; неизвестные поля сохраняются.

import 'dart:convert';

import '../data/game_data.dart';
import '../data/levels.dart';
import '../data/workshop_data.dart';
import 'storage.dart';
import 'upgrades.dart' as up;

const saveKey = 'petropavlovsk.save';
const saveVersion = 3;

typedef Json = Map<String, Object?>;

/// Итог боя для профиля (как `res` в `Profile.recordResult`).
class BattleResult {
  final bool win;
  final List<bool> stars;
  final num powderSpent;
  final Map<String, int> sunkTypes;
  final Map<String, int> routedTypes;

  const BattleResult({
    required this.win,
    required this.stars,
    required this.powderSpent,
    this.sunkTypes = const {},
    this.routedTypes = const {},
  });

  factory BattleResult.fromJson(Json j) {
    Map<String, int> types(Object? v) => v is Map
        ? {for (final e in v.entries) e.key.toString(): (e.value! as num).toInt()}
        : <String, int>{};
    return BattleResult(
      win: j['win'] == true,
      stars: [for (final s in (j['stars'] as List<Object?>? ?? const [])) s == true],
      powderSpent: (j['powderSpent'] as num?) ?? 0,
      sunkTypes: types(j['sunkTypes']),
      routedTypes: types(j['routedTypes']),
    );
  }

  Json toJson() => {
        'win': win,
        'stars': stars,
        'powderSpent': powderSpent,
        'sunkTypes': sunkTypes,
        'routedTypes': routedTypes,
      };
}

class Profile {
  final GameData game;
  final Storage storage;
  final void Function(String)? onWarn;

  Profile(this.game, this.storage, {this.onWarn}) : data = {};

  /// JSON-форма `Profile.data`; её и пишет [save].
  Json data;

  /// Переходы между версиями: `migrations[n]` переводит запись версии n в версию n + 1.
  /// 3 — сохранения версий 1–2 сбрасываются (решение пользователя), перехода нет.
  late final Map<int, Json Function(Json)> migrations = {
    // 2 — мастерская: за полученные звёзды начисляется казна, пушка поддержки — на стене
    1: (d) {
      var stars = 0;
      final lv = d['levels'];
      if (lv is Map) {
        for (final r in lv.values) {
          final s = r is Map ? r['stars'] : null;
          if (s is List) stars += s.where((e) => e == true).length;
        }
      }
      final starReward = ((game.baseConfig['economy']! as Json)['starReward']! as num);
      final t = d['treasury'];
      d['treasury'] = (t is num && t != 0 ? t : 0) + stars * starReward;
      d['fortSpot'] = 'wall';
      return d;
    },
  };

  num get treasury => data['treasury']! as num;
  String get fortSpot => data['fortSpot']! as String;
  Json get upgrades => data['upgrades']! as Json;
  Json get ammo => data['ammo']! as Json;
  Json get _levels => data['levels']! as Json;

  void _warn(String m) => onWarn?.call(m);

  Json fresh() => {
        'version': saveVersion,
        'treasury': 0, // казна, руб.
        'levels': <String, Object?>{}, // id уровня → {stars, won, plays, bestPowder}
        'upgrades': <String, Object?>{}, // ключ улучшения → купленный уровень
        'ammo': <String, Object?>{}, // тип ядра → купленный запас
        'fortSpot': 'wall', // где стоит единственная пушка поддержки
      };

  Json load() {
    String? raw;
    try {
      raw = storage.read(saveKey);
    } catch (_) {
      // хранилище недоступно
    }
    data = raw != null && raw.isNotEmpty ? migrate(raw) : fresh();
    return data;
  }

  Json migrate(String raw) {
    Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      parsed = null;
    }
    if (parsed is! Map || parsed['version'] is! num) {
      _warn('Сохранение повреждено — начинаем заново');
      return fresh();
    }
    var d = <String, Object?>{for (final e in parsed.entries) e.key.toString(): e.value};
    num v = d['version']! as num;
    if (v > saveVersion) {
      _warn('Сохранение из более новой версии игры (${_fmtVersion(v)}) — читаем как есть');
    }
    while (v < saveVersion) {
      final step = v == v.truncate() ? migrations[v.toInt()] : null;
      if (step == null) {
        _warn('Нет перехода с версии ${_fmtVersion(v)} — начинаем заново');
        return fresh();
      }
      d = step(d);
      v = v + 1;
      d['version'] = v;
    }
    // Недостающие поля — из свежего профиля
    return {...fresh(), ...d};
  }

  static String _fmtVersion(num v) => v == v.truncate() ? '${v.toInt()}' : '$v';

  bool save() {
    try {
      if (storage.write(saveKey, jsonEncode(data))) return true;
    } catch (_) {
      // ниже — предупреждение
    }
    _warn('Не удалось сохранить прогресс');
    return false;
  }

  void reset() {
    data = fresh();
    save();
  }

  // ---------- Прогресс ----------

  /// Только по боям, которые есть в кампании (записи удалённых боёв не считаются).
  bool hasProgress() => game.levels.list.any((l) => _levels[l.id] != null);

  /// Запись боя; по умолчанию — новая карта (в `data` не попадает).
  Json levelRecord(String id) {
    final r = _levels[id];
    if (r is Map<String, Object?>) return r;
    return {
      'stars': [false, false, false],
      'won': false,
      'plays': 0,
      'bestPowder': null,
    };
  }

  int starCount(String id) =>
      (levelRecord(id)['stars']! as List<Object?>).where((e) => e == true).length;

  int totalStars() => game.levels.list.fold(0, (n, l) => n + starCount(l.id));

  /// Бой открыт, если выигран предыдущий; первому бою главы нужно ещё набрать звёзды главы.
  /// Выигранный бой не закрывается никогда.
  bool isUnlocked(LevelDef level) {
    if (levelRecord(level.id)['won'] == true) return true;
    final prev = game.levels.prev(level);
    if (prev != null && levelRecord(prev.id)['won'] != true) return false;
    return starsMissing(level) == 0;
  }

  /// Сколько звёзд не хватает, чтобы открыть главу этого боя.
  int starsMissing(LevelDef level) {
    if (!game.levels.isChapterStart(level)) return 0;
    final need = game.chapters[level.chapter]!.stars - totalStars();
    return need > 0 ? need : 0;
  }

  /// Кампания пройдена — выигран последний бой.
  bool campaignDone() {
    final last = game.levels.last();
    return last != null && levelRecord(last.id)['won'] == true;
  }

  /// Итог боя: звёзды копятся, записывается и сохраняется. Казна: за каждый
  /// потопленный корабль и за каждую впервые полученную звезду.
  ({Json record, Json reward}) recordResult(LevelDef level, BattleResult res) {
    final r = levelRecord(level.id);
    final reward = rewardFor(r, res);
    r['plays'] = ((r['plays'] as num?) ?? 0).toInt() + 1;
    if (res.win) {
      r['won'] = true;
      final had = r['stars']! as List<Object?>;
      r['stars'] = [
        for (var i = 0; i < had.length; i++)
          had[i] == true || (i < res.stars.length && res.stars[i]),
      ];
      final best = r['bestPowder'];
      if ((best == null && r.containsKey('bestPowder')) ||
          (best is num && res.powderSpent < best)) {
        r['bestPowder'] = res.powderSpent;
      }
    }
    _levels[level.id] = r;
    data['treasury'] = treasury + (reward['total']! as num);
    save();
    return (record: r, reward: reward);
  }

  /// Добавочные деньги в казну (удвоение награды за просмотр рекламы — только в приложении).
  void addTreasury(num amount) {
    if (amount <= 0) return;
    data['treasury'] = treasury + amount;
    save();
  }

  /// Награда за бой: `{ships, stars, newStars, total}` ([record] — запись до этого результата).
  /// Корабли — потопленные и ушедшие разбитыми, по одной цене.
  Json rewardFor(Json record, BattleResult res) {
    final e = game.baseConfig['economy']! as Json;
    final shipReward = e['shipReward']! as Json;
    final starReward = e['starReward']! as num;
    final had = record['stars']! as List<Object?>;
    var newStars = 0;
    if (res.win) {
      for (var i = 0; i < res.stars.length; i++) {
        if (res.stars[i] && !(i < had.length && had[i] == true)) newStars++;
      }
    }
    num pay(Map<String, int> types) {
      num sum = 0;
      for (final t in types.entries) {
        final price = shipReward[t.key];
        sum += (price is num && price != 0 ? price : 0) * t.value;
      }
      return sum;
    }

    final ships = pay(res.sunkTypes) + pay(res.routedTypes);
    return {
      'ships': ships,
      'stars': newStars * starReward,
      'newStars': newStars,
      'total': ships + newStars * starReward,
    };
  }

  // ---------- Мастерская ----------

  WorkshopData get _ws => game.workshop;

  UpgradeDef _upDef(String key) => _ws.upgrades.firstWhere((u) => u.key == key);

  int upgradeLevel(String key, [Json? profile]) =>
      up.upgradeLevel(_upDef(key), profile ?? data);

  /// Можно ли купить следующий уровень: `{lvl, max, price, stars, ok, reason}`.
  Json upgradeStatus(String key) {
    final u = _upDef(key);
    final lvl = upgradeLevel(key);
    if (lvl >= u.maxLevel) {
      return {'lvl': lvl, 'max': u.maxLevel, 'price': null, 'ok': false, 'reason': 'максимум'};
    }
    final stars = lvl + 1 < _ws.upgradeStars.length ? _ws.upgradeStars[lvl + 1] : 0;
    final st = <String, Object?>{
      'lvl': lvl,
      'max': u.maxLevel,
      'price': u.prices[lvl],
      'stars': stars,
      'ok': false,
    };
    for (final e in u.requires.entries) {
      if (upgradeLevel(e.key) < e.value) {
        final branch = _ws.branches.firstWhere((b) => b.key == _upDef(e.key).branch);
        return {...st, 'reason': 'сначала — ${branch.name.toLowerCase()}'};
      }
    }
    if (totalStars() < stars) return {...st, 'reason': 'нужно $stars ★'};
    if (treasury < u.prices[lvl]) return {...st, 'reason': 'не хватает казны'};
    return {...st, 'ok': true, 'reason': ''};
  }

  bool buyUpgrade(String key) {
    final st = upgradeStatus(key);
    if (st['ok'] != true) return false;
    data['treasury'] = treasury - (st['price']! as num);
    upgrades[key] = (st['lvl']! as int) + 1;
    save();
    return true;
  }

  /// Ядра открываются, когда открыт хоть один бой их главы (или дальше).
  bool ammoOpen(String type) => game.levels.list
      .any((l) => l.chapter >= _ws.ammo[type]!.chapter && isUnlocked(l));

  int _have(String type) {
    final v = ammo[type];
    return v is num && v != 0 ? v.toInt() : 0;
  }

  Json ammoStatus(String type) {
    final a = _ws.ammo[type]!;
    final have = _have(type);
    final st = <String, Object?>{'have': have, 'max': a.max, 'price': a.price, 'ok': false};
    if (!ammoOpen(type)) return {...st, 'reason': 'откроется в главе ${a.chapter}'};
    if (have >= a.max) return {...st, 'reason': 'максимум'};
    if (treasury < a.price) return {...st, 'reason': 'не хватает казны'};
    return {...st, 'ok': true, 'reason': ''};
  }

  bool buyAmmo(String type) {
    final st = ammoStatus(type);
    if (st['ok'] != true) return false;
    data['treasury'] = treasury - (st['price']! as num);
    ammo[type] = (st['have']! as int) + 1;
    save();
    return true;
  }

  /// Выпущено купленное ядро: оно потрачено (вернёт только перезапуск боя).
  void spendAmmo(String type) {
    final n = _have(type) - 1;
    ammo[type] = n > 0 ? n : 0;
    save();
  }

  void setFortSpot(String spot) {
    data['fortSpot'] = spot == 'tower' ? 'tower' : 'wall';
    save();
  }

  /// Профиль со всеми улучшениями и полным запасом ядер (для бота; в сохранение не пишется).
  Json maxed() {
    final p = fresh();
    for (final u in _ws.upgrades) {
      (p['upgrades']! as Json)[u.key] = u.maxLevel;
    }
    for (final a in _ws.ammo.values) {
      (p['ammo']! as Json)[a.key] = a.max;
    }
    return p;
  }

  /// Модификаторы профиля поверх собранной конфигурации боя.
  Json applyModifiers(Json cfg, [Json? profile]) {
    up.applyModifiers(cfg, profile ?? data, _ws);
    return cfg;
  }
}

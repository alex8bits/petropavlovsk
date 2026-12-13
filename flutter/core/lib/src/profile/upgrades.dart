// Улучшения мастерской: дословный перенос `UPGRADES` из js/profile.js (value/apply),
// `upgradeLevel` и `applyModifiers`. Цены, максимумы, ветки — в workshop.json, сюда не дублируются.
//
// Конфиг — сырая карта, как `cfg` в JS; профиль — карта в формате Profile.data.

import 'dart:math' as math;

import '../data/workshop_data.dart';
import '../text/format.dart';

/// Меняет собранную конфигурацию боя (не BASE_CFG); вызывается и для уровня 0.
typedef ApplyFn = void Function(Map<String, Object?> cfg, int l);

/// Текст значения улучшения на уровне [l] (как на экране мастерской).
typedef ValueFn = String Function(int l);

/// Вложенная карта конфигурации: `sub(cfg, 'playerCannon')`.
Map<String, Object?> sub(Map<String, Object?> m, String k) =>
    m[k] as Map<String, Object?>;

/// Функции улучшений по ключам `UPGRADES` (порядок `apply` — в workshop.json).
final Map<String, ({ApplyFn apply, ValueFn value})> upgradeFns = {
  'accuracy': (
    apply: (cfg, l) {
      final pc = sub(cfg, 'playerCannon');
      pc['spread'] = lerp(2.5, 1.0, l, 5);
      pc['speedSpread'] = lerp(0.06, 0.025, l, 5);
    },
    value: (l) =>
        '±${fmtNum(lerp(2.5, 1.0, l, 5), 2)}° и ±${fmtNum(lerp(6, 2.5, l, 5), 1)}%',
  ),
  'repair': (
    apply: (cfg, l) {
      sub(cfg, 'playerCannon')['repairTime'] = lerp(12, 8, l, 5);
    },
    value: (l) => '${fmtNum(lerp(12, 8, l, 5))} с',
  ),
  'capacity': (
    apply: (cfg, l) {
      sub(cfg, 'powderStore')['capacity'] = jsRound(lerp(60, 110, l, 5));
    },
    value: (l) => '${jsRound(lerp(60, 110, l, 5))} мешков',
  ),
  'resupply': (
    apply: (cfg, l) {
      sub(cfg, 'powderStore')['resupplyEvery'] = lerp(5.5, 3, l, 5);
    },
    value: (l) => 'мешок за ${fmtNum(lerp(5.5, 3, l, 5))} с',
  ),
  'supportCount': (
    apply: (cfg, l) {
      final fg = sub(cfg, 'fortGuns');
      final count = fg['count'] as num;
      fg['count'] = math.min(count, l);
    },
    value: (l) => l == 0 ? 'нет' : '$l ${l == 1 ? 'пушка' : 'пушки'}',
  ),
  'supportRange': (
    apply: (cfg, l) {
      sub(cfg, 'fortGuns')['maxRange'] = lerp(32, 40, l, 5);
    },
    value: (l) => '${fmtNum(lerp(32, 40, l, 5))} м',
  ),
  'supportReload': (
    apply: (cfg, l) {
      sub(cfg, 'fortGuns')['reload'] = lerp(2.8, 2.0, l, 5);
    },
    value: (l) => '${fmtNum(lerp(2.8, 2.0, l, 5), 2)} с',
  ),
  'masonry': (
    apply: (cfg, l) {
      final k = lerp(1, 2, l, 5);
      final brick = sub(cfg, 'brick');
      brick['jointBreakForce'] = (brick['jointBreakForce']! as num) * k;
      brick['jointBreakTorque'] = (brick['jointBreakTorque']! as num) * k;
    },
    value: (l) => '× ${fmtNum(lerp(1, 2, l, 5))}',
  ),
  'rampart': (
    apply: (cfg, l) {
      sub(cfg, 'rampart')['level'] = l;
    },
    value: (l) =>
        const ['нет', 'низкий вал', 'вал повыше', 'высокий вал с фашинами'][l],
  ),
};

/// Текущий уровень улучшения из профиля: от 0 до `maxLevel`, отсутствие — 0.
int upgradeLevel(UpgradeDef up, Map<String, Object?> profile) {
  final ups = profile['upgrades'];
  final raw = ups is Map<String, Object?> ? ups[up.key] : null;
  final v = raw is num ? raw : 0;
  return v.clamp(0, up.maxLevel).toInt();
}

/// Модификаторы профиля поверх собранной конфигурации (как `Profile.applyModifiers`):
/// 1) каждое улучшение по порядку [WorkshopData.upgrades] — и на уровне 0;
/// 2) `ammoGift` — выданное уровнем запасом; 3) купленные ядра — к выданным (только типы
/// из [WorkshopData.ammo] и `n > 0`); 4) место пушки поддержки.
void applyModifiers(
  Map<String, Object?> cfg,
  Map<String, Object?> profile,
  WorkshopData ws,
) {
  for (final up in ws.upgrades) {
    _fns(up.key).apply(cfg, upgradeLevel(up, profile));
  }
  final ammo = sub(cfg, 'ammo');
  cfg['ammoGift'] = Map<String, Object?>.of(ammo);
  final bought = profile['ammo'];
  if (bought is Map<String, Object?>) {
    for (final e in bought.entries) {
      final n = e.value;
      if (ws.ammo.containsKey(e.key) && n is num && n > 0) {
        ammo[e.key] = (ammo[e.key] as num? ?? 0) + n;
      }
    }
  }
  sub(cfg, 'fortGuns')['spot'] =
      profile['fortSpot'] == 'tower' ? 'tower' : 'wall';
}

/// Проверка соответствия: у каждого улучшения из данных есть функции и наоборот.
/// Бросает [StateError], если расходится.
void checkUpgradeFns(WorkshopData ws) {
  final keys = {for (final u in ws.upgrades) u.key};
  for (final k in keys) {
    if (!upgradeFns.containsKey(k)) {
      throw StateError('Нет функций для улучшения «$k»');
    }
  }
  for (final k in upgradeFns.keys) {
    if (!keys.contains(k)) {
      throw StateError('Лишние функции для улучшения «$k» — нет в workshop.json');
    }
  }
}

({ApplyFn apply, ValueFn value}) _fns(String key) {
  final fns = upgradeFns[key];
  if (fns == null) throw StateError('Нет функций для улучшения «$key»');
  return fns;
}

import 'fn_ref.dart';
import 'json_util.dart';

class Branch {
  final String key;
  final String name;
  final String note;

  const Branch({required this.key, required this.name, required this.note});

  factory Branch.fromJson(Map<String, Object?> j) => Branch(
        key: j['key']! as String,
        name: j['name']! as String,
        note: j['note']! as String,
      );
}

class UpgradeDef {
  final String key;
  final String branch;
  final String name;
  final int maxLevel;
  final List<int> prices;
  final String hint;
  final Map<String, int> requires;
  final FnRef valueFn;
  final FnRef applyFn;

  const UpgradeDef({
    required this.key,
    required this.branch,
    required this.name,
    required this.maxLevel,
    required this.prices,
    required this.hint,
    this.requires = const {},
    required this.valueFn,
    required this.applyFn,
  });

  factory UpgradeDef.fromJson(Map<String, Object?> j) {
    final req = j['requires'];
    return UpgradeDef(
      key: j['key']! as String,
      branch: j['branch']! as String,
      name: j['name']! as String,
      maxLevel: (j['maxLevel']! as num).toInt(),
      prices: [
        for (final p in j['prices']! as List<Object?>) (p! as num).toInt(),
      ],
      hint: j['hint']! as String,
      requires: req == null
          ? const {}
          : {
              for (final e in mapOf(req).entries) e.key: (e.value! as num).toInt(),
            },
      valueFn: FnRef.tryParse(j['value'])!,
      applyFn: FnRef.tryParse(j['apply'])!,
    );
  }
}

class AmmoDef {
  final String key;
  final int price;
  final int max;
  final int chapter;
  final String hint;

  const AmmoDef({
    required this.key,
    required this.price,
    required this.max,
    required this.chapter,
    required this.hint,
  });

  factory AmmoDef.fromJson(String key, Map<String, Object?> j) => AmmoDef(
        key: key,
        price: (j['price']! as num).toInt(),
        max: (j['max']! as num).toInt(),
        chapter: (j['chapter']! as num).toInt(),
        hint: j['hint']! as String,
      );
}

class WorkshopData {
  final List<Branch> branches;
  final List<int> upgradeStars;

  /// В порядке файла — это порядок `apply`.
  final List<UpgradeDef> upgrades;

  /// С сохранением порядка файла.
  final Map<String, AmmoDef> ammo;

  const WorkshopData({
    required this.branches,
    required this.upgradeStars,
    required this.upgrades,
    required this.ammo,
  });

  factory WorkshopData.fromJson(Map<String, Object?> j) => WorkshopData(
        branches: [
          for (final b in j['branches']! as List<Object?>)
            Branch.fromJson(mapOf(b)),
        ],
        upgradeStars: [
          for (final s in j['upgradeStars']! as List<Object?>)
            (s! as num).toInt(),
        ],
        upgrades: [
          for (final u in j['upgrades']! as List<Object?>)
            UpgradeDef.fromJson(mapOf(u)),
        ],
        ammo: {
          for (final e in mapOf(j['ammo']).entries)
            e.key: AmmoDef.fromJson(e.key, mapOf(e.value)),
        },
      );
}

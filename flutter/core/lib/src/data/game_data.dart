import 'dart:convert';

import 'json_util.dart';
import 'levels.dart';
import 'workshop_data.dart';

/// Реестр уровней; API как у `Levels` в вебе.
class Levels {
  final List<LevelDef> list;
  final Map<String, Battery> _batteries;

  Levels(this.list, this._batteries);

  LevelDef? get(String id) {
    for (final l in list) {
      if (l.id == id) return l;
    }
    return null;
  }

  LevelDef? _byN(int n) {
    for (final l in list) {
      if (l.n == n) return l;
    }
    return null;
  }

  LevelDef? next(LevelDef l) => _byN(l.n + 1);
  LevelDef? prev(LevelDef l) => _byN(l.n - 1);
  LevelDef? last() => list.isEmpty ? null : list.last;
  Battery batteryOf(LevelDef l) => _batteries[l.battery]!;

  /// Первый бой главы: нет предыдущего боя или его глава другая.
  bool isChapterStart(LevelDef l) {
    final p = prev(l);
    return p == null || p.chapter != l.chapter;
  }
}

class GameData {
  /// config.json как есть. Только чтение: перед слиянием копировать, не мутировать.
  final Map<String, Object?> baseConfig;
  final Map<String, Battery> batteries;
  final Levels levels;
  final Map<int, Chapter> chapters;
  final Epilogue epilogue;
  final WorkshopData workshop;
  final Map<String, Object?> meta;

  GameData._(this.baseConfig, this.batteries, this.levels, this.chapters,
      this.epilogue, this.workshop, this.meta);

  /// [files] — содержимое файлов выгрузки по именам (`'config.json'`, ...).
  /// Проверяет то же, что `Levels.add` в вебе; при ошибке — [FormatException].
  static GameData parse(Map<String, String> files) {
    Map<String, Object?> load(String name) {
      final s = files[name];
      if (s == null) throw FormatException('Нет файла $name');
      return mapOf(jsonDecode(s));
    }

    final baseConfig = load('config.json');
    final batJson = load('batteries.json');
    final batteries = <String, Battery>{
      for (final e in batJson.entries) e.key: Battery.fromJson(e.key, mapOf(e.value)),
    };
    final camp = load('campaign.json');
    final chapters = <int, Chapter>{
      for (final e in mapOf(camp['chapters']).entries)
        int.parse(e.key): Chapter.fromJson(mapOf(e.value)),
    };
    final epilogue = Epilogue.fromJson(mapOf(camp['epilogue']));
    final workshop = WorkshopData.fromJson(load('workshop.json'));
    final meta = load('meta.json');

    final ships = baseConfig['ships'];
    bool isShip(String type) =>
        ships is Map<String, Object?> && ships[type] is Map<String, Object?>;

    final levelsJson = jsonDecode(files['levels.json'] ?? (throw const FormatException('Нет файла levels.json')));
    final list = <LevelDef>[];
    for (final raw in levelsJson as List<Object?>) {
      final j = mapOf(raw);
      final id = (j['id'] ?? '?').toString();
      for (final k in ['id', 'n', 'chapter', 'title', 'fleet', 'battery']) {
        if (j[k] == null) throw FormatException('Уровень $id: нет поля $k');
      }
      final LevelDef def;
      try {
        def = LevelDef.fromJson(j);
      } on TypeError catch (e) {
        throw FormatException('Уровень $id: неверный формат ($e)');
      }
      if (list.any((l) => l.id == def.id)) {
        throw FormatException('Уровень $id добавлен дважды');
      }
      final bat = batteries[def.battery];
      if (bat == null) {
        throw FormatException('Уровень $id: неизвестная батарея ${def.battery}');
      }
      final scene = (bat.config['scene'] ?? baseConfig['scene']) as String?;
      if (scene == 'harbour') {
        final allies = def.config['allies'] != null
            ? [for (final a in def.config['allies']! as List<Object?>) AllyDef.fromJson(mapOf(a))]
            : bat.allies;
        if (!allies.any((a) => a.key == true)) {
          throw FormatException('Уровень $id: нет своего корабля с key');
        }
        if (!allies.any((a) => a.player == true)) {
          throw FormatException('Уровень $id: нет своего корабля с player');
        }
        for (final a in allies) {
          if (!isShip(a.type)) {
            throw FormatException('Уровень $id: неизвестный корабль ${a.type}');
          }
        }
      }
      if (!chapters.containsKey(def.chapter)) {
        throw FormatException('Уровень $id: нет главы ${def.chapter}');
      }
      for (final e in def.fleet) {
        if (!isShip(e.type)) {
          throw FormatException('Уровень $id: неизвестный корабль ${e.type}');
        }
        final x0 = e.x0;
        if (x0 != null && !x0.isFinite) {
          throw FormatException('Уровень $id: x0 — не число');
        }
      }
      if (def.win.type != 'sinkAll' && def.win.type != 'survive') {
        throw FormatException('Уровень $id: неизвестное условие победы ${def.win.type}');
      }
      if (def.win.type == 'survive' && !((def.win.time ?? 0) > 0)) {
        throw FormatException('Уровень $id: у боя на удержание нет time');
      }
      list.add(def);
    }
    list.sort((a, b) => a.n.compareTo(b.n));
    return GameData._(baseConfig, batteries, Levels(list, batteries), chapters,
        epilogue, workshop, meta);
  }
}

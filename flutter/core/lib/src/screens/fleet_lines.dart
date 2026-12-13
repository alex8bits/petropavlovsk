// Состав эскадры для брифинга: перенос `fleetHtml` из js/screens.js.

import '../data/game_data.dart';
import '../data/levels.dart';
import '../text/format.dart';

/// Строка списка эскадры. Именованный корабль — [flag] (`'france'` | `'uk'`), [name] и
/// [detail] (тип строчными и пометки); безымянные — группа «Тип × n»: [flag] и [name] пусты,
/// [detail] — вся строка.
class FleetLine {
  final String? flag;
  final String? name;
  final String detail;

  const FleetLine({this.flag, this.name, required this.detail});

  /// Плоский текст строки, как `text(li)` эталона.
  String get plain => name == null ? detail : '$name $detail';

  @override
  String toString() => plain;
}

/// Именованные корабли (в порядке записи), затем безымянные по типам («Учебный щит × 5»).
List<FleetLine> fleetLines(GameData d, LevelDef l) {
  final ships = d.baseConfig['ships']! as Map<String, Object?>;
  String typeName(String t) => (ships[t]! as Map<String, Object?>)['name']! as String;

  final lines = <FleetLine>[];
  final count = <String, int>{};
  for (final e in l.fleet) {
    if (e.name == null || e.name!.isEmpty) {
      count[e.type] = (count[e.type] ?? 0) + 1;
    }
  }
  for (final e in l.fleet) {
    if (e.name == null || e.name!.isEmpty) continue;
    final hp = e.hpMul;
    final sp = e.speedMul;
    final leave = e.leaveAt;
    lines.add(FleetLine(
      flag: e.flag == 'france' ? 'france' : 'uk',
      name: e.name,
      detail: typeName(e.type).toLowerCase() +
          (hp != null && hp > 1 ? ', прочнее обычного' : '') +
          (sp != null && sp > 1 ? ', быстрый' : '') +
          (leave != null && leave != 0 ? ', уйдёт через ${fmtTime(leave)}' : ''),
    ));
  }
  for (final e in count.entries) {
    lines.add(FleetLine(detail: '${typeName(e.key)} × ${e.value}'));
  }
  return lines;
}

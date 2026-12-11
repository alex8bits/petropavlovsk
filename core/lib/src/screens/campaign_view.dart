// Меню и карта кампании: что считает `Screens.menu`/`Screens.map`/`mapSvg` в js/screens.js,
// готовыми строками и флагами (без вёрстки).

import '../data/game_data.dart';
import '../data/levels.dart';
import '../profile/profile.dart';
import '../text/format.dart';
import 'ui_text.dart';

/// Следующий бой, который стоит сыграть: первый открытый и ещё не выигранный.
LevelDef? nextToPlay(GameData d, Profile p) {
  for (final l in d.levels.list) {
    if (p.isUnlocked(l) && p.levelRecord(l.id)['won'] != true) return l;
  }
  return null;
}

String _batteryShortName(Battery b) => b.name.replaceFirst('Батарея ', '');

/// Меню: есть ли прогресс (кнопка «Продолжить») и строка под кнопками.
class MenuView {
  final bool hasProgress;

  /// «Звёзд: N из M» (+ « · кампания пройдена»); `null` без прогресса.
  final String? note;

  const MenuView({required this.hasProgress, this.note});

  factory MenuView.of(GameData d, Profile p) {
    final has = p.hasProgress();
    return MenuView(
      hasProgress: has,
      note: has
          ? UiText.menuNote(p.totalStars(), d.levels.list.length * 3, p.campaignDone())
          : null,
    );
  }
}

/// Строка списка боёв.
class LevelRow {
  final String id;
  final int n;
  final String title;

  /// `дата · имя батареи без «Батарея »`.
  final String sub;

  /// Звёзды записи; `null` у закрытого боя.
  final List<bool>? stars;
  final bool locked;
  final bool next;

  const LevelRow({
    required this.id,
    required this.n,
    required this.title,
    required this.sub,
    required this.stars,
    required this.locked,
    required this.next,
  });
}

/// Заголовок главы и её бои.
class ChapterGroup {
  final int n;
  final String title;

  /// Сколько звёзд не хватает до главы; `null`, если глава открыта по звёздам.
  final int? missing;
  final List<LevelRow> rows;

  const ChapterGroup({
    required this.n,
    required this.title,
    required this.missing,
    required this.rows,
  });

  /// Плоский текст заголовка, как в эталоне: «Глава 2 · Подход эскадры нужно ещё 2 ★».
  String get plainTitle =>
      'Глава $n · $title${missing != null ? ' ${UiText.gate(missing!)}' : ''}';
}

/// Точка батареи на карте-лоции.
class MapPoint {
  final String battery;
  final double x;
  final double y;

  /// Сторона подписи: `'left'` | `'right'`.
  final String side;

  /// `'next'` | `'done'` | `'open'` | `'locked'`.
  final String cls;

  /// Имя батареи без «Батарея ».
  final String label;

  /// Подпись боёв целиком: «бои 1 · 2 · 4 · 9».
  final String nums;

  const MapPoint({
    required this.battery,
    required this.x,
    required this.y,
    required this.side,
    required this.cls,
    required this.label,
    required this.nums,
  });
}

class CampaignView {
  /// Казна строкой («12 345 руб.»).
  final String treasury;

  /// «N из M».
  final String starsTotal;
  final bool done;

  /// Плашка пройденной кампании; `null`, пока не пройдена.
  final String? winNote;
  final LevelDef? next;
  final List<ChapterGroup> chapters;
  final List<MapPoint> points;

  const CampaignView({
    required this.treasury,
    required this.starsTotal,
    required this.done,
    required this.winNote,
    required this.next,
    required this.chapters,
    required this.points,
  });

  /// Подпись главной кнопки: «Бой N: title»; `null`, если играть нечего.
  String? get nextLabel => next == null ? null : UiText.nextBattle(next!.n, next!.title);

  factory CampaignView.of(GameData d, Profile p) {
    final list = d.levels.list;
    final next = nextToPlay(d, p);
    final done = p.campaignDone();

    final chapters = <ChapterGroup>[];
    int? chapter;
    List<LevelRow>? rows;
    for (final l in list) {
      if (l.chapter != chapter) {
        chapter = l.chapter;
        final missing = p.starsMissing(l);
        rows = <LevelRow>[];
        chapters.add(ChapterGroup(
          n: chapter,
          title: d.chapters[chapter]!.title,
          missing: missing > 0 ? missing : null,
          rows: rows,
        ));
      }
      final open = p.isUnlocked(l);
      final rec = p.levelRecord(l.id);
      rows!.add(LevelRow(
        id: l.id,
        n: l.n,
        title: l.title,
        sub: '${l.date ?? ''} · ${_batteryShortName(d.levels.batteryOf(l))}',
        stars: open ? [for (final s in rec['stars']! as List<Object?>) s == true] : null,
        locked: !open,
        next: identical(next, l),
      ));
    }

    final points = <MapPoint>[];
    for (final e in d.batteries.entries) {
      final b = e.value;
      final levels = list.where((l) => l.battery == e.key).toList();
      final open = levels.where(p.isUnlocked);
      final allWon = levels.isNotEmpty && levels.every((l) => p.levelRecord(l.id)['won'] == true);
      final isNext = next != null && next.battery == e.key;
      points.add(MapPoint(
        battery: e.key,
        x: b.mapX,
        y: b.mapY,
        side: (b.mapSide != null && b.mapSide!.isNotEmpty)
            ? b.mapSide!
            : (b.mapX < 300 ? 'left' : 'right'),
        cls: isNext ? 'next' : allWon ? 'done' : open.isNotEmpty ? 'open' : 'locked',
        label: _batteryShortName(b),
        nums: UiText.battleNums(levels.map((l) => l.n).toList()),
      ));
    }

    return CampaignView(
      treasury: rub((p.data['treasury'] as num?) ?? 0),
      starsTotal: UiText.starsOf(p.totalStars(), list.length * 3),
      done: done,
      winNote: done ? UiText.campaignWinNote : null,
      next: next,
      chapters: chapters,
      points: points,
    );
  }
}

/// Бой, который открывает касание точки батареи (design п. 5): первый (по `n`) открытый
/// невыигранный бой этой батареи; иначе открытый с наибольшим `n`; открытых нет — `null`.
LevelDef? tapTarget(GameData d, Profile p, String battery) {
  final open = d.levels.list.where((l) => l.battery == battery && p.isUnlocked(l)).toList();
  if (open.isEmpty) return null;
  for (final l in open) {
    if (p.levelRecord(l.id)['won'] != true) return l;
  }
  return open.last;
}

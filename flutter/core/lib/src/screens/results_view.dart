// Итоги боя: что считает `Screens.results` в js/screens.js и `Game.onEnd` в js/app.js,
// готовыми строками и флагами (без вёрстки).

import '../battle/results.dart';
import '../data/game_data.dart';
import '../data/levels.dart';
import '../profile/profile.dart';
import '../text/format.dart';
import 'briefing_view.dart' show BriefingButton;
import 'star_conditions.dart';
import 'ui_text.dart';

/// Входные данные экрана итогов (`{ level, res, record, reward, unlocked, finished }`).
class ResultsParams {
  final LevelDef level;
  final BattleResults res;

  /// Запись боя после результата (`Profile.recordResult`).
  final Json record;

  /// Награда: `{ships, stars, newStars, total}`.
  final Json reward;

  /// Бой, который открылся этой победой; иначе `null`.
  final LevelDef? unlocked;

  /// Последний бой кампании выигран.
  final bool finished;

  /// Результат записан в профиль (награда в казне); `false` — служебный бой.
  final bool recorded;

  const ResultsParams({
    required this.level,
    required this.res,
    required this.record,
    required this.reward,
    required this.unlocked,
    required this.finished,
    this.recorded = false,
  });

  /// Записывает результат в профиль и считает, что открылось (как `Game.onEnd` в js/app.js).
  factory ResultsParams.record(GameData d, Profile p, LevelDef level, BattleResults res) {
    final next = d.levels.next(level);
    final wasOpen = next != null && p.isUnlocked(next);
    final r = p.recordResult(level, res.toBattleResult());
    final unlocked = next != null && !wasOpen && p.isUnlocked(next) ? next : null;
    return ResultsParams(
      level: level,
      res: res,
      record: r.record,
      reward: r.reward,
      unlocked: unlocked,
      finished: res.win && next == null,
      recorded: true,
    );
  }

  /// Без записи в профиль (служебные бои): запись боя — как есть, награда — расчётная.
  factory ResultsParams.preview(GameData d, Profile p, LevelDef level, BattleResults res) {
    final record = p.levelRecord(level.id);
    return ResultsParams(
      level: level,
      res: res,
      record: record,
      reward: p.rewardFor(record, res.toBattleResult()),
      unlocked: null,
      finished: res.win && d.levels.next(level) == null,
    );
  }
}

class ResultsView {
  final bool win;

  /// «Победа» / «Поражение».
  final String h2;

  /// «Название боя · сообщение».
  final String sub;
  final List<bool> stars;

  /// Плашка под звёздами; `null`, если нечего сказать.
  final String? note;

  /// `'win'` | `'gate'`; `null` без плашки.
  final String? noteKind;

  /// Условия звёзд: [star] — получена ли звезда в этом бою.
  final List<({bool star, String text})> conds;

  /// Строки списка «параметр — значение»; «Казна» — плоским текстом
  /// («+320 руб. (за корабли …, за … ) · всего … руб.»).
  final List<(String, String)> rows;

  /// Части строки «Казна» для вёрстки.
  final String rewardMain;
  final String rewardDetail;
  final String treasuryTotal;

  /// Звёзды за все попытки (`record.stars`), если бой выигран; иначе `null`.
  final List<bool>? allStars;

  /// Можно перейти к следующему бою (победа и он открыт).
  final bool canNext;
  final LevelDef? next;
  final bool finished;
  final List<BriefingButton> buttons;

  const ResultsView({
    required this.win,
    required this.h2,
    required this.sub,
    required this.stars,
    required this.note,
    required this.noteKind,
    required this.conds,
    required this.rows,
    required this.rewardMain,
    required this.rewardDetail,
    required this.treasuryTotal,
    required this.allStars,
    required this.canNext,
    required this.next,
    required this.finished,
    required this.buttons,
  });

  factory ResultsView.of(GameData d, Profile p, ResultsParams r) {
    final level = r.level;
    final res = r.res;
    final record = r.record;
    final next = d.levels.next(level);
    final conds = starConditions(level);
    final won = record['won'] == true;
    final unlocked = r.unlocked;
    final missing = next != null && unlocked == null && won ? p.starsMissing(next) : 0;

    String? note;
    String? noteKind;
    if (r.finished) {
      note = UiText.resultFinishedNote;
      noteKind = 'win';
    } else if (unlocked != null && unlocked.chapter != level.chapter) {
      note = UiText.chapterOpened(unlocked.chapter, d.chapters[unlocked.chapter]!.title);
      noteKind = 'win';
    } else if (missing > 0) {
      note = UiText.chapterGate(next!.chapter, missing);
      noteKind = 'gate';
    }

    final canNext = res.win && next != null && p.isUnlocked(next);

    final reward = r.reward;
    final newStars = (reward['newStars']! as num).toInt();
    final rewardMain = UiText.rewardMain(reward['total']! as num);
    final rewardDetail = UiText.rewardDetail(
      UiText.rewardShips(reward['ships']! as num),
      newStars > 0 ? UiText.rewardNewStars(newStars, reward['stars']! as num) : UiText.noNewStars,
    );
    final treasuryTotal = UiText.treasuryTotal(p.treasury);

    final integrity = res.integrity;
    final rows = <(String, String)>[
      (UiText.dtSunk, UiText.sunkValue(res.sunk, res.total)),
      if (res.routed > 0) (UiText.dtRouted, UiText.routedValue(res.routed)),
      integrity == null
          ? (UiText.dtShips, UiText.alliesValue(res.alliesAfloat, res.alliesTotal))
          : (UiText.dtFortress, UiText.integrityValue(jsRound(integrity * 100))),
      (UiText.dtPowderSpent, UiText.powderValue(res.powderSpent)),
      (
        UiText.dtAccuracy,
        res.shots > 0
            ? UiText.accuracyValue(jsRound(res.accuracy * 100), res.hits, res.shots)
            : UiText.noShots
      ),
      (UiText.dtTime, fmtTime(res.time)),
      (UiText.dtTreasury, '$rewardMain $rewardDetail · $treasuryTotal'),
    ];

    final highlight = canNext || r.finished;
    return ResultsView(
      win: res.win,
      h2: res.win ? UiText.resultWin : UiText.resultLose,
      sub: UiText.resultSub(level.title, res.message),
      stars: List.of(res.stars),
      note: note,
      noteKind: noteKind,
      conds: [
        for (var i = 0; i < conds.length; i++)
          (star: i < res.stars.length && res.stars[i], text: conds[i]),
      ],
      rows: rows,
      rewardMain: rewardMain,
      rewardDetail: rewardDetail,
      treasuryTotal: treasuryTotal,
      allStars: won
          ? [for (final s in record['stars']! as List<Object?>) s == true]
          : null,
      canNext: canNext,
      next: next,
      finished: r.finished,
      buttons: [
        if (canNext)
          BriefingButton(act: 'briefing', id: next.id, text: UiText.nextBattleButton, primary: true),
        if (r.finished)
          const BriefingButton(act: 'epilogue', text: UiText.epilogue, primary: true),
        BriefingButton(act: 'restart', text: UiText.again, primary: !highlight),
        BriefingButton(
            act: 'workshop', id: (canNext ? next : level).id, text: UiText.workshop),
        const BriefingButton(act: 'map', text: UiText.toMap),
      ],
    );
  }
}

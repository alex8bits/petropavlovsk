// Мастерская: что считают `Screens.workshop`, `workshopSections`, `sectionCard`, `upgradeRow`
// и `ammoRow` в js/screens.js, готовыми строками и флагами (без вёрстки).

import '../data/game_data.dart';
import '../data/levels.dart';
import '../data/workshop_data.dart';
import '../profile/profile.dart';
import '../profile/upgrades.dart';
import '../text/format.dart';
import 'ui_text.dart';

/// Карточка раздела мастерской (ветка улучшений или «Ядра»).
class SectionCard {
  /// Ключ ветки или `'ammo'`.
  final String key;
  final String name;
  final String note;

  /// Куплено уровней (ядер) из возможных.
  final int done;
  final int max;

  /// Сколько покупок можно сделать сейчас.
  final int can;

  /// Заполнение полосы, 0…100.
  final int pct;

  /// «уровней: N из M» / «ядер: N из M».
  final String foot;

  /// Всё куплено (`done >= max`).
  final bool maxed;

  /// Метка справа от [foot]: «всё куплено», «можно купить: N» или `null`.
  final String? badge;

  const SectionCard({
    required this.key,
    required this.name,
    required this.note,
    required this.done,
    required this.max,
    required this.can,
    required this.pct,
    required this.foot,
    required this.maxed,
    required this.badge,
  });
}

/// Улучшение в разделе.
class UpgradeRow {
  final String key;
  final String name;
  final int lvl;
  final int max;

  /// Значение сейчас и после покупки (`null` на максимуме).
  final String now;
  final String? next;
  final String hint;

  /// Цена строкой («80 руб.»); `null` на максимуме.
  final String? price;

  /// Покупка доступна.
  final bool ok;

  /// Причина, почему нельзя; `null`, если можно или максимум.
  final String? why;
  final bool maxed;

  const UpgradeRow({
    required this.key,
    required this.name,
    required this.lvl,
    required this.max,
    required this.now,
    required this.next,
    required this.hint,
    required this.price,
    required this.ok,
    required this.why,
    required this.maxed,
  });
}

/// Покупное ядро в разделе «Ядра».
class AmmoRow {
  final String type;

  /// «{Название} ядро».
  final String name;

  /// «N шт. в запасе».
  final String have;
  final int haveCount;
  final int max;
  final String hint;

  /// «+1 за N руб.»; `null` на максимуме запаса.
  final String? price;
  final bool ok;
  final String? why;
  final bool maxed;

  const AmmoRow({
    required this.type,
    required this.name,
    required this.have,
    required this.haveCount,
    required this.max,
    required this.hint,
    required this.price,
    required this.ok,
    required this.why,
    required this.maxed,
  });
}

/// Открытый раздел: заголовок, пояснение и строки (одни из двух списков пусты).
class WorkshopSection {
  final String key;
  final String name;
  final String note;
  final List<UpgradeRow> upgrades;
  final List<AmmoRow> ammo;

  const WorkshopSection({
    required this.key,
    required this.name,
    required this.note,
    required this.upgrades,
    required this.ammo,
  });
}

class WorkshopView {
  /// Казна строкой («12 345 руб.»).
  final String treasury;

  /// Звёзд всего (число после ★ в шапке).
  final int starsTotal;

  /// Пояснение со списком порогов звёзд.
  final String intro;

  /// Бой, к брифингу которого вернуться; `null` — нет.
  final LevelDef? backLevel;

  /// Подпись кнопки возврата к бою; `null` без [backLevel].
  final String? backLabel;
  final List<SectionCard> sections;

  /// Открытый раздел; `null` — список разделов.
  final WorkshopSection? section;

  const WorkshopView({
    required this.treasury,
    required this.starsTotal,
    required this.intro,
    required this.backLevel,
    required this.backLabel,
    required this.sections,
    required this.section,
  });

  factory WorkshopView.of(GameData d, Profile p, {String? back, String? section}) {
    final ws = d.workshop;
    final backLevel = back == null ? null : d.levels.get(back);

    UpgradeRow upgradeRow(UpgradeDef u) {
      final st = p.upgradeStatus(u.key);
      final lvl = st['lvl']! as int;
      final fn = upgradeFns[u.key]!.value;
      final hasNext = lvl < u.maxLevel;
      final ok = hasNext && st['ok'] == true;
      return UpgradeRow(
        key: u.key,
        name: u.name,
        lvl: lvl,
        max: u.maxLevel,
        now: fn(lvl),
        next: hasNext ? fn(lvl + 1) : null,
        hint: u.hint,
        price: hasNext ? rub(st['price']! as num) : null,
        ok: ok,
        why: hasNext && !ok ? st['reason']! as String : null,
        maxed: !hasNext,
      );
    }

    AmmoRow ammoRow(AmmoDef a) {
      final st = p.ammoStatus(a.key);
      final have = st['have']! as int;
      final maxed = have >= a.max;
      final ok = !maxed && st['ok'] == true;
      final ball = (d.baseConfig['balls']! as Map<String, Object?>)[a.key]! as Map<String, Object?>;
      return AmmoRow(
        type: a.key,
        name: UiText.ammoName(ball['name']! as String),
        have: UiText.ammoHave(have),
        haveCount: have,
        max: a.max,
        hint: a.hint,
        price: maxed ? null : UiText.ammoBuy(a.price),
        ok: ok,
        why: !maxed && !ok ? st['reason']! as String : null,
        maxed: maxed,
      );
    }

    SectionCard card(String key, String name, String note, bool ammo, int done, int max, int can) {
      final maxed = done >= max;
      return SectionCard(
        key: key,
        name: name,
        note: note,
        done: done,
        max: max,
        can: can,
        pct: max > 0 ? jsRound(100 * done / max) : 0,
        foot: UiText.sectionFoot(ammo, done, max),
        maxed: maxed,
        badge: maxed ? UiText.allBought : (can > 0 ? UiText.canBuy(can) : null),
      );
    }

    final sections = <SectionCard>[];
    final branchUpgrades = <String, List<UpgradeDef>>{};
    for (final b in ws.branches) {
      final ups = ws.upgrades.where((u) => u.branch == b.key).toList();
      branchUpgrades[b.key] = ups;
      final st = [for (final u in ups) p.upgradeStatus(u.key)];
      sections.add(card(
        b.key,
        b.name,
        b.note,
        false,
        st.fold(0, (s, x) => s + (x['lvl']! as int)),
        st.fold(0, (s, x) => s + (x['max']! as int)),
        st.where((x) => x['ok'] == true).length,
      ));
    }
    final ast = [for (final a in ws.ammo.values) p.ammoStatus(a.key)];
    sections.add(card(
      'ammo',
      'Ядра',
      UiText.ammoSectionNote,
      true,
      ast.fold(0, (s, x) => s + (x['have']! as int)),
      ast.fold(0, (s, x) => s + (x['max']! as int)),
      ast.where((x) => x['ok'] == true).length,
    ));

    WorkshopSection? open;
    if (section != null) {
      for (final c in sections) {
        if (c.key != section) continue;
        open = WorkshopSection(
          key: c.key,
          name: c.name,
          note: c.note,
          upgrades: c.key == 'ammo' ? const [] : [for (final u in branchUpgrades[c.key]!) upgradeRow(u)],
          ammo: c.key == 'ammo' ? [for (final a in ws.ammo.values) ammoRow(a)] : const [],
        );
      }
    }

    return WorkshopView(
      treasury: rub(p.treasury),
      starsTotal: p.totalStars(),
      intro: UiText.workshopIntro(ws.upgradeStars),
      backLevel: backLevel,
      backLabel: backLevel == null ? null : UiText.backToBattle(backLevel.n, backLevel.title),
      sections: sections,
      section: open,
    );
  }
}

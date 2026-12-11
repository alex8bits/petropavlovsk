// Брифинг боя: что считает `Screens.briefing` в js/screens.js, готовыми строками и флагами.

import '../config/build_config.dart';
import '../data/game_data.dart';
import '../data/levels.dart';
import '../profile/profile.dart';
import '../profile/upgrades.dart';
import '../text/format.dart';
import 'fleet_lines.dart';
import 'star_conditions.dart';
import 'ui_text.dart';

/// Строка списка «параметр — значение» (`dt`/`dd`).
class BriefingRow {
  final String label;

  /// Плоский текст `dd`, как `text(dd)` эталона: для сверки с эталоном. У строки с выбором места —
  /// вместе с подписями сегментов («… на крепости: на стене на башне»). UI при [spot] != null
  /// рисует [spotLead] и сегменты `UiText.spotWall`/`UiText.spotTower`, а не [value].
  final String value;

  /// Строки флота у «Эскадры»; иначе `null`.
  final List<FleetLine>? fleet;

  /// Текущее место пушки поддержки `'wall'` | `'tower'`, если его можно выбрать; иначе `null`.
  final String? spot;

  /// Текст перед сегментом выбора места («1 пушка на крепости»), если [spot] задан.
  final String? spotLead;

  const BriefingRow({
    required this.label,
    required this.value,
    this.fleet,
    this.spot,
    this.spotLead,
  });
}

/// Кнопка экрана: действие, id боя (если есть), подпись.
class BriefingButton {
  final String act;
  final String? id;
  final String text;
  final bool primary;

  const BriefingButton({required this.act, this.id, required this.text, this.primary = false});
}

class BriefingView {
  /// «Глава N · бой n · date».
  final String sub;
  final String title;
  final List<String> history;
  final String? briefing;
  final List<BriefingRow> rows;

  /// Условия звёзд: [star] — получена ли звезда за это условие.
  final List<({bool star, String text})> conds;
  final List<BriefingButton> buttons;

  /// Бой на сцене «ковш» (орудие на «Авроре»).
  final bool harbour;

  /// Пушек поддержки сейчас и мест на батарее.
  final int support;
  final int slots;

  /// Можно ли выбрать место одной пушки (стена / башня).
  final bool spotChoice;

  const BriefingView({
    required this.sub,
    required this.title,
    required this.history,
    required this.briefing,
    required this.rows,
    required this.conds,
    required this.buttons,
    required this.harbour,
    required this.support,
    required this.slots,
    required this.spotChoice,
  });

  /// Плоский текст `dd` ровно как в эталоне.
  static String plainDd(BriefingRow r) => r.value;

  factory BriefingView.of(GameData d, Profile p, LevelDef level) {
    final rec = p.levelRecord(level.id);
    final bat = d.levels.batteryOf(level);
    final cfg = buildConfigMap(d, level, p.data);
    final maxCfg = buildConfigMap(d, level, p.maxed());
    bool truthy(Object? v) => v != null && v != false && v != 0;
    Map<String, Object?> m(Map<String, Object?> c, String k) => c[k]! as Map<String, Object?>;

    final ps = m(cfg, 'powderStore');
    final support = (m(cfg, 'fortGuns')['count']! as num).toInt();
    final slots = (m(maxCfg, 'fortGuns')['count']! as num).toInt();
    final harbour = cfg['scene'] == 'harbour';
    final spotChoice = !harbour && support == 1 && slots == 2;
    final spot = m(cfg, 'fortGuns')['spot'] == 'tower' ? 'tower' : 'wall';

    final aboard = [
      for (final a in (cfg['allies'] as List<Object?>? ?? const []))
        if ((a! as Map<String, Object?>)['support'] == true) (a as Map<String, Object?>)['name']! as String,
    ].take(support).map(UiText.aboardName).join(' и ');

    final balls = m(cfg, 'balls');
    final ammo = [
      for (final e in (m(cfg, 'ammo')).entries)
        if ((e.value! as num) > 0)
          '${(m(balls, e.key)['name']! as String).toLowerCase()} — ${jsNum(e.value! as num)} шт.',
    ].join(', ');

    final String supportLead;
    if (support > 0) {
      supportLead =
          '$support ${plural(support, 'пушка', 'пушки', 'пушек')} ${harbour ? '— на $aboard' : 'на крепости'}';
    } else if (slots > 0) {
      supportLead =
          'нет — купите в мастерской (на батарее $slots ${plural(slots, 'место', 'места', 'мест')})';
    } else {
      supportLead = 'нет — стреляете только вы';
    }

    final start = (ps['start']! as num).toInt();
    final capacity = (ps['capacity']! as num).toInt();
    final powderText = ps['resupply'] == false
        ? '$start ${plural(start, 'мешок', 'мешка', 'мешков')} в погребе, подвоза нет'
        : '$start ${plural(start, 'мешок', 'мешка', 'мешков')} ${start > capacity ? 'завезено заранее (склад вмещает $capacity)' : 'на складе (вмещает $capacity)'}, подвоз — мешок за ${jsNum(ps['resupplyEvery']! as num).replaceAll('.', ',')} с';

    final fleet = fleetLines(d, level);
    final commanderPart = bat.commander != '—' ? '. Командир — ${bat.commander}' : '';
    final rows = <BriefingRow>[
      harbour
          ? BriefingRow(
              label: UiText.dtPlace,
              value: '${bat.name} — ${bat.place}$commanderPart; ${bat.guns}')
          : BriefingRow(
              label: UiText.dtBattery,
              value: '${bat.name} — ${bat.place}. Командир — ${bat.commander}; ${bat.guns}'),
      BriefingRow(label: UiText.dtFleet, value: fleet.map((f) => f.plain).join(' '), fleet: fleet),
      spotChoice && support > 0
          ? BriefingRow(
              label: UiText.dtSupport,
              value: '$supportLead: ${UiText.spotWall} ${UiText.spotTower}',
              spot: spot,
              spotLead: supportLead)
          : BriefingRow(label: UiText.dtSupport, value: supportLead),
      BriefingRow(label: UiText.dtPowder, value: powderText),
      BriefingRow(
          label: UiText.dtBalls,
          value: 'чугунные без счёта${ammo.isNotEmpty ? '; $ammo' : ''}'),
      if (!harbour && truthy(m(cfg, 'rampart')['level']))
        BriefingRow(
            label: UiText.dtRampart,
            value:
                '${upgradeFns['rampart']!.value((m(cfg, 'rampart')['level']! as num).toInt())} перед стеной'),
      if (truthy(m(cfg, 'weather')['fog']))
        const BriefingRow(label: UiText.dtWeather, value: 'туман и волнение'),
    ];

    final stars = rec['stars']! as List<Object?>;
    final conds = starConditions(level);
    return BriefingView(
      sub: UiText.briefingSub(level.chapter, level.n, level.date ?? ''),
      title: level.title,
      history: level.history,
      briefing: level.briefing,
      rows: rows,
      conds: [
        for (var i = 0; i < conds.length; i++)
          (star: i < stars.length && stars[i] == true, text: conds[i]),
      ],
      buttons: [
        BriefingButton(act: 'start', id: level.id, text: UiText.toBattle, primary: true),
        BriefingButton(act: 'workshop', id: level.id, text: UiText.workshop),
        const BriefingButton(act: 'map', text: UiText.toMap),
      ],
      harbour: harbour,
      support: support,
      slots: slots,
      spotChoice: spotChoice,
    );
  }
}

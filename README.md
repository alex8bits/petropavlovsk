# Петропавловск — Flutter (Android)

Перенос браузерной игры «Петропавловск» (оборона берега 1854 года) на Flutter для Android.
Эталон поведения и баланса — веб-версия в `E:\web\projects\game`.

## Структура

- `core/` — чистый Dart: конфиг, физика (forge2d), бой, бот. Без Flutter.
- `core/assets/data` — выгрузка данных из веба (JSON: конфиг, батареи, уровни, мастерская, тексты). Руками не править.
- `core/test/reference` — эталон: ответы JS на набор входов, по которым сверяются тесты. Руками не править.
- `app/` — Flutter-приложение (Android): экраны, канвас, звук.
- Корень — Dart workspace (`pubspec.yaml`), общий `analysis_options.yaml`.

## Команды

```
dart pub get                  # из корня
cd core && dart test          # тесты ядра
cd core && dart run bin/probe.dart
cd app && flutter run         # запуск на Android

# из корня веб-репо (E:\web\projects\game), после правки данных или баланса:
node tools/export-data.js        # → core/assets/data
node tools/export-reference.js   # → core/test/reference
```

Версию веба, с которой сделана выгрузка, показывает `core/assets/data/meta.json` (`webCommit`).

Физика — forge2d 0.14.2+1 (чистый Dart, Box2D 2.x). На 0.15 (нативный Box2D v3) не обновлять без решения.

## Проба на телефоне

Приложение `app/` крутит сцену пробы физики (`ProbeScene`) в реальном времени: переключатель
`S2 стена` / `S3 фрегат` / `S5 нагрузка` сверху, касание экрана стреляет ядром, слева сверху — время
шага физики (`mean / p95`, части `forces / world / joints`), число тел и соединений, целость, FPS.
Кнопка «Сброс замера» обнуляет статистику (для S5 — после 10 с работы сцены записать `mean` и `p95`,
цель p95 ≤ 4 мс).

Телефон — по USB, с отладкой по USB. Замер — только в режиме profile (в debug Dart медленнее в разы):

```
flutter devices
cd app && flutter run --profile -d <id>
```

## Бой и бот (этап 2)

Бой без картинки (логика боя по `js/main.js`, физика forge2d) и бот — в `core/`, без Flutter.

- `core/lib/src/battle/` — бой: `events.dart` (события), `particles.dart` (частицы — только данные),
  `entities.dart` и `entity_types.dart` (берег, крепость, корабли, ядра, пушки), `game.dart` и части
  `game_contacts`, `game_damage`, `game_ship`, `game_ai`, `game_player`, `game_end` (спавн, контакты, урон,
  корабль, ИИ, игрок, итоги), `results.dart` (итоги и звёзды), `tutorial.dart` и `tutorial_fns.dart`
  (подсказки), `mechanics_scenarios.dart` (сценарии M1–M8 для сверки механик).
- `core/lib/src/bot/bot.dart` — бот (по `tools/bot.js`).
- `core/bin/bot.dart` — запуск бота, `core/bin/mechanics.dart` — сверка механик с вебом,
  `core/tool/compare_bot.dart` — сравнение сводок веба и порта.
- `core/test/reference/` — эталоны веба, руками не править: `entities.json`, `mechanics_web.json`,
  `bot_web_max.json`, `bot_web_zero.json`, `bot_web_zero_passive.json`.

Команды (из корня порта):

```
dart run core:bot --level krasny-yar --profile max --runs 4
dart run core:bot --campaign --profile zero --runs 4 [--passive] [--json | --out file]
```

Из `core/`:

```
dart run bin/mechanics.dart --seeds 20 --compare test/reference/mechanics_web.json
dart run tool/compare_bot.dart --web <web.json[,…]> --dart <dart.json[,…]> [--md]
```

Обновление эталонов веба — из корня веб-репо (`E:\web\projects\game`); нужен planck 1.0.0 в
`tools/.cache/planck.min.js` (или путь в `PLANCK_JS`; при отсутствии файл скачивается с jsdelivr):

```
node tools/export-reference.js                          # entities.json и эталоны данных
node tools/mechanics-node.js                            # mechanics_web.json (полный прогон ~30 мин)
node tools/bot-node.js --profile max --runs 4
node tools/bot-node.js --profile zero --runs 4 --passive
```

Флаги: `mechanics-node.js --only M1,M2 --seeds N --out <file>`; `bot-node.js --profile zero|max --runs N
[--passive] [--ids a,b] [--seed S] [--out <file>]`. По умолчанию эталоны пишутся в `core/test/reference/`.

Отчёт этапа 2 и сверка с вебом — [docs/stage2-report.md](docs/stage2-report.md).

## Бой на телефоне (этап 3)

Бой с простой графикой: сцена (`CustomPainter`), панель и кнопки — виджеты в `Stack`, без Flame
(отступление от плана, решение пользователя; дизайн — `.claude/thoughts/design/` веб-репо). Логика боя — та же, что в `core/`.

Запуск (из корня порта):

```
cd app && flutter run -d <id>            # телефон по USB; замер FPS — с --profile
cd app && flutter run --profile -d <id>
cd app && flutter run -d chrome          # только для разработки
```

Экран «Выбор боя»: профиль (без прокачки / полная), «Подсказки», «Показывать FPS», «Проба физики».

Управление на телефоне (альбомная ориентация):

- протяжка пальцем вверх-вниз — угол (8 px на градус, `kAimPxPerDeg` в `app/lib/battle/controls.dart`);
- ▲ ▼ — слева внизу (удержание, как ↑↓);
- «Огонь!» — справа внизу;
- порох 1–5 и ядро — слева сверху;
- ⏸ (вверху по центру), «Назад» и сворачивание приложения — пауза.

Клавиши в Chrome: ↑↓ (и W/S) — угол, ←→ — порох, пробел — выстрел, Q — ядро, Esc — пауза.

Файлы `app/lib/battle/`:

- `battle_route.dart` — `openBattle`: открывает экран боя маршрутом;
- `battle_screen.dart` — экран боя: цикл с фиксированным шагом 1/60 с, пауза, «Назад», сворачивание, клавиши, итоги;
- `camera.dart` — `BattleCamera`: мир 48 × 27 м вписан в экран, ось Y вверх;
- `scene_painter.dart` — `paintScene`/`ScenePainter`: сцена на `CustomPainter` (тела, вода, ядра, пушка, траектория, полосы кораблей);
- `hud_state.dart` — неизменяемый снимок значений панели (`FireState`, полосы своих кораблей);
- `hud.dart` — `BattleHud`: панель боя виджетами, обновляется только при изменении снимка;
- `controls.dart` — `AimDragLayer` (протяжка), `HoldButton` (▲ ▼), `FireButton` («Огонь!»), `kAimPxPerDeg`;
- `perf.dart` — `PerfMeter`: FPS и средние / p95 времени шага и отрисовки (оверлей «Показывать FPS»).

Прочее:

- `app/lib/data/asset_data.dart` — `loadGameDataFromAssets`: читает JSON из ассетов пакета `core` и разбирает `GameData`;
- `app/lib/launcher_screen.dart` — экран «Выбор боя» и пункт «Проба физики»;
- ассеты данных — `core/pubspec.yaml`, `flutter: assets: - assets/data/` (пакет `core`, путь `packages/core/assets/data/`).

Тесты приложения:

```
cd app && flutter test
```

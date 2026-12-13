# Петропавловск — Flutter (Android)

Перенос браузерной игры «Петропавловск» (оборона берега 1854 года) на Flutter для Android.
Эталон поведения и баланса — веб-версия в корне этого репозитория (папка `flutter/` — порт).
Правила работы, сверка решений с вебом и отличия порта — [CLAUDE.md](CLAUDE.md).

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

# из корня репозитория (веб), после правки данных или баланса:
node tools/export-data.js        # → core/assets/data
node tools/export-reference.js   # → core/test/reference

# выпускная сборка (этап 7): обфусцированный общий APK, подписанный ключом из app/android/key.properties,
# APK и символы — в release/ (в git не попадает); подробно — docs/release.md
tool/build_release.ps1
# из папки flutter/: docs/icon-concepts/1-v2.png → иконки Android, заставка и docs/store/icon-512.png
powershell -NoProfile -ExecutionPolicy Bypass -File tool/export_icons.ps1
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

Обновление эталонов веба — из корня репозитория; нужен planck 1.0.0 в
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
(отступление от плана, решение пользователя; дизайн — `.claude/thoughts/design/` в корне репозитория (локально, не в git)). Логика боя — та же, что в `core/`.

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

## Экраны и кампания (этап 4)

Меню, карта, брифинги, мастерская, пауза, итоги, эпилог и настройки; сквозной проход кампании — в тесте.
Логика экранов — в `core/` (тексты, сборка видов), виджеты — в `app/`.

Файлы:

- `core/lib/src/screens/` — то, что считает экраны, без вёрстки: `ui_text.dart` (`UiText` — все тексты интерфейса,
  сверены с `screens.json`), `campaign_view.dart` (`MenuView`, `CampaignView`, `nextToPlay`, `tapTarget`),
  `briefing_view.dart`, `star_conditions.dart`, `fleet_lines.dart`, `results_view.dart` (`ResultsParams.record` /
  `preview`, `ResultsView`), `workshop_view.dart`; `core/lib/src/text/format.dart` — `fmtTime`, `rub`;
- `app/lib/app_controller.dart` — `AppController`: текущий экран, `act(act, id)` (кнопки брифинга и итогов),
  `startBattle(level, {restart})` с запасом ядер на начало боя (`ammoAtStart`), `onBack()` (кнопка «Назад»),
  итоги боя (`game.onEnd` → `ResultsParams.record` → экран итогов);
- `app/lib/app_shell.dart` — `AppShell(controller, {beforeStep})`: Stack из фона, боя, затемнения и текущего экрана;
  `PopScope` отдаёт «Назад» контроллеру;
- `app/lib/ui/iron/` — набор «Чугун» (как `css/ui.css`): `IronPanel` (`iron_panel.dart`), `IronButton` и `LevelRowButton`
  (`iron_button.dart`, подписи — прописными), `Medal`, `Stars`, `DefList`, `IronSwitch`, `SegToggle` (`iron_widgets.dart`);
  `starText` — ★ ☆ ▲ ▼ ⏸ рисуются кодом (их нет в шрифтах); стрелки ← ↑ → ↓ в текстах уровней остаются текстом;
- `app/lib/screens/` — экраны: `menu_screen`, `confirm_new_screen`, `map_screen` + `map_painter` (лоция и точки батарей),
  `briefing_screen`, `workshop_screen`, `pause_screen`, `results_screen`, `epilogue_screen`, `settings_screen`, `backdrop`;
- `app/lib/storage/prefs_storage.dart` — `PrefsStorage` на `shared_preferences`: чтение из кэша, запись в фоне; ключи
  те же, что в вебе (`petropavlovsk.save`, `petropavlovsk.settings`), формат JSON тот же.

Картинки и эталон текстов:

- `app/assets/ui/` — `map_base.png` (основа карты), `title_plate.png` (доска-заголовок), `grain.png` (зерно «Чугуна»).
  Снимаются из веба: `node tools/export-ui-art.js` в корне репозитория (headless Edge или Chrome, нужен интернет для шрифтов).
  Перезапускать после правки карты, доски или зерна;
- `core/test/reference/screens.json` — тексты экранов из веба: `node tools/export-reference.js` (там же). Тесты
  `core/test/screens/` сверяют с ним `UiText`, склонения и виды.

Служебное: пункт «Служебное» в настройках (экран «Выбор боя», `LauncherScreen`) — только в отладочной сборке (`kDebugMode`).
В релизе его нет.

Отличия от веба:

- касание точки батареи на карте открывает брифинг (в вебе точки на карте не нажимаются, только список боёв); закрытые точки ничего не делают;
- «Назад»: на карте — в меню, на итогах — на карту (бой при этом останавливается), на брифинге и эпилоге — на карту;
  на паузе — продолжить;
- на паузе подпись ««Назад» — продолжить» вместо «Esc»; подсказка «M — звук» в приложении не показывается;
- справка о касаниях — в настройках («Управление в бою»).

Тесты:

- `app/test/campaign_e2e_test.dart` — проход от меню «Продолжить» через карту, брифинг и бой 12 (бот) до итогов,
  эпилога и карты, затем новый профиль из того же хранилища видит `campaignDone()`. Бот — подкласс `Bot`,
  который берёт бомбы, калёное, тяжёлое (порядок `Bot.campaign`): базовый бот с одними чугунными проигрывает бой 12;
- `app/test/support/snapshot.dart` — хелперы тестов экранов: `makeTestController` (контроллер на памяти), шрифты и зерно для снимков;
- снимки экранов в PNG — `flutter test --dart-define=SNAPSHOTS=true test/snapshots_test.dart` (без флага — пропускаются).

Готово, когда: кампания проходится от меню до эпилога, прогресс переживает перезапуск приложения.

## Рисунок (этап 5)

Рисунок боя и фона экранов — перенос `js/render.js`, `js/ground.js`, `js/guns.js`, `js/flags.js` на `dart:ui` `Canvas`.
Только картинка: физика, баланс и бот не затронуты.

Каталог `app/lib/render/`:

- `battle_renderer.dart` — `BattleRenderer.paint(canvas, size, game, cam, art, clock)`: слои в порядке `render.js: draw`
  (небо, облака, дальний берег, земля, флагшток, кирпичи, вал, пушки, корабли, ядра, отсвет огня, частицы, вода под маской
  земли, передние частицы, туман); `RenderClock` — время и случайность рисунка вместо `performance.now()` и `Math.random`;
- `scene_art.dart` — `SceneArt` (небо и земля одного боя: `prepare`, ключ `keyFor`, `matches`) и `SharedArt` (каустики,
  заготовки клубов дыма и языков огня; общие на все бои, `SharedArt.load()` / `current`);
- `sky_art.dart` (небо, облака, туман), `ground_art.dart` (земля, маска для воды `groundClipPath`, дальний берег),
  `water_art.dart` (вода, круги, бурун, дно, лучи, каустики; `drawWaterBackdrop` — вода без боя), `ship_art.dart`,
  `gun_art.dart`, `fort_art.dart` (крепость, вал, флагшток), `flags.dart`, `particle_art.dart`;
- `bake/` — заготовки пикселей (шум, небо, земля, каустики, спрайты частиц) без `dart:ui`: считаются в фоновом
  изоляте (`Isolate.run`) во время брифинга, картинки собираются на главном потоке через `premultiplied()`.

Фон экранов (`app/lib/screens/backdrop.dart`) рисует те же слои без боя: небо, облака, дальний берег, землю, флагшток
(не в ковше), воду под маской земли и туман. В меню — сцена `menu` по базовой конфигурации, на брифинге — берег батареи
боя. Заготовки — свой `SceneArt`; пока не готовы, показывается прежняя простая картинка.

Эталоны и снимки:

- `app/test/reference/art/` — эталоны веба для тестов рисунка: `node tools/export-art-reference.js` в корне репозитория;
- `app/test/web_shots/` — снимки боёв веба для сравнения глазами: `node tools/export-battle-shots.js`
  (флаги `--ids`, `--size`, `--dpr`, `--steps`, `--seed`);
- снимки порта в PNG — `flutter test test/snapshots_test.dart test/snapshots_map_test.dart --dart-define=SNAPSHOTS=true
  [--dart-define=SNAPSHOT_DIR=...]` (без флага пропускаются; бой снимает `snapshotBattle` в `test/support/snapshot.dart`).

## Звук (этап 6)

Звук боя и интерфейса — перенос `js/audio.js` на `flutter_soloud`. Ядро звук не знает: события приходят из `Game`
через интерфейс `GameEvents`, бот и тесты ядра создают `Game` с `NoEvents` и звука не слышат.

Каталог `app/lib/audio/`:

- `sound_manifest.dart` — разбор `assets/sounds/manifest.json` (события, варианты, громкости, эхо, прибой);
- `audio_backend.dart` — интерфейс движка (загрузка, проигрывание с громкостью, панорамой и скоростью, петля,
  пауза всех голосов, общая громкость);
- `game_sound.dart` — `GameSound` (логика `Sound.play`: выбор варианта, разброс высоты и громкости, мин. интервалы,
  порог тихих ударов), `BattleSounds` (фильтр паузы, переход событий `GameEvents`);
- `ambient.dart` — прибой (петли, громкость от волнения);
- `soloud_backend.dart` — реализация `AudioBackend` на `flutter_soloud`;
- `audio_service.dart` — `AudioService`, один на приложение: запуск движка и загрузка звуков в фоне (без звука игра
  идёт как прежде), настройки звука и громкости, прибой по таймеру, пауза всех голосов при сворачивании,
  `BattleSounds` для нового боя (`AppController`). Щелчок кнопок экранов — `UiSound` в `app/lib/ui/iron/`.

`flutter_soloud` собирает C++-часть SoLoud из исходников под каждую цель, в том числе под Windows для `flutter test`
в `app` — нужен компилятор C++ (Visual Studio Build Tools с «Desktop development with C++»).

Ассеты `app/assets/sounds/` (OGG и `manifest.json`) — выгрузка из веба, руками не править:
`node tools/export-sfx.js` в корне репозитория (флаги `--out`, `--only`, `--seed`, `--hashes`).
Скрипт рисует звуки в headless Edge/Chrome тем же кодом `Sound`, режет записи и кодирует OGG переносным ffmpeg
(`tools/.cache/ffmpeg`, проверка SHA-256; путь можно задать переменной `FFMPEG`). Перезапускать после правки
`js/audio.js` или `sounds/`. Константы панорамы и прибоя выписаны в инструменте вручную — при правке игры сверять.

Тесты: `app/test/audio/` — на подделке `AudioBackend`; сверка манифеста — каждое событие `GameEvents` и `click`
есть в манифесте, все файлы лежат в ассетах.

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

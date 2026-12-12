/// Снимки экранов в PNG для показа (не golden-сравнение).
///
/// Настоящие шрифты и картинки подгружаются вручную, чтобы текст не был «квадратиками».
/// Тест-снимок пишет файлы только при `--dart-define=SNAPSHOTS=true`; папка — `--dart-define=SNAPSHOT_DIR=...`.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/render/battle_renderer.dart';
import 'package:petropavlovsk/render/scene_art.dart';
import 'package:petropavlovsk/screens/backdrop.dart';
import 'package:petropavlovsk/ui/iron/iron_theme.dart';

const snapshotsEnabled = bool.fromEnvironment('SNAPSHOTS');
const snapshotDir = String.fromEnvironment(
  'SNAPSHOT_DIR',
  defaultValue: r'C:\Users\Alex\AppData\Local\Temp\claude\s\898614359355\scratchpad\stage4',
);

/// Контроллер на памяти; [profile] — поля `Profile.data` поверх чистых.
AppController makeTestController(GameData data, {Map<String, Object?>? profile}) {
  final storage = MemoryStorage();
  final p = Profile(data, storage)..load();
  if (profile != null) p.data = {...p.data, ...profile};
  return AppController(data: data, profile: p, settings: Settings(storage)..load());
}

/// Профиль с пройденным первым боем (есть «Продолжить»).
void giveProgress(AppController c) {
  final first = c.data.levels.list.first;
  c.profile.data = {
    ...c.profile.data,
    'levels': {
      first.id: {
        'stars': [true, true, false],
        'won': true,
      },
    },
  };
}

Future<void> _loadFamily(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(rootBundle.load(f));
  }
  await loader.load();
}

/// Шрифты, картинки и зерно «Чугуна». Вызывать один раз в начале теста.
Future<void> loadSnapshotAssets(WidgetTester tester) async {
  await tester.runAsync(() async {
    await _loadFamily('OldStandardTT', [
      'assets/fonts/oldstandardtt/OldStandard-Regular.ttf',
      'assets/fonts/oldstandardtt/OldStandard-Bold.ttf',
      'assets/fonts/oldstandardtt/OldStandard-Italic.ttf',
    ]);
    await _loadFamily('PTSerif', [
      'assets/fonts/ptserif/PT_Serif-Web-Regular.ttf',
      'assets/fonts/ptserif/PT_Serif-Web-Bold.ttf',
      'assets/fonts/ptserif/PT_Serif-Web-Italic.ttf',
    ]);
    await IronTheme.loadGrain();
  });
}

/// Рисует [screen] на тёмном фоне в окне [size] и пишет PNG `snapshotDir/name`.
Future<void> snapshotScreen(
  WidgetTester tester,
  Widget screen,
  String name, {
  Size size = const Size(844, 390),
  double pixelRatio = 2,
  AppController? backdrop,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
    home: RepaintBoundary(
      key: key,
      child: Stack(children: [
        Positioned.fill(child: ScreenBackdrop(controller: backdrop, fixedTime: backdrop == null ? null : 3)),
        Positioned.fill(child: screen),
      ]),
    ),
  ));
  await tester.runAsync(() async {
    final ctx = tester.element(find.byKey(key));
    for (final path in ['assets/ui/title_plate.png', 'assets/ui/map_base.png']) {
      await precacheImage(AssetImage(path), ctx);
    }
  });
  await tester.pump();
  // фон готовит заготовки в изолятах: дождаться и перерисовать
  // (готовность приходит из реального изолята, а продолжения живут в зоне теста — их двигает pump)
  for (var i = 0; i < 400 && ScreenBackdrop.pending.isNotEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 100));
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$snapshotDir${Platform.pathSeparator}$name');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

/// Сцена боя [levelId] после [steps] шагов — в PNG `snapshotDir/name`, без виджетов.
Future<void> snapshotBattle(
  String levelId, {
  int steps = 240,
  Size size = const Size(844, 390),
  double pixelRatio = 2,
  required String name,
  bool fire = false,
  bool maxed = false,
}) async {
  final data = await loadGameDataFromAssets();
  final game = Game(data, seed: 1)..start(data.levels.get(levelId)!, maxed ? maxedProfileMap(data.workshop) : freshProfileMap());
  for (var i = 0; i < steps; i++) {
    game.step(1 / 60);
  }
  if (fire) {
    // выстрел игрока и два шага — лафет откатывается
    game.playerFire();
    for (var i = 0; i < 2; i++) {
      game.step(1 / 60);
    }
  }
  final cam = BattleCamera.forGame(size, game.cfg);
  final art = SceneArt();
  await SharedArt.load();
  await art.prepare(cfg: game.cfg, levelId: levelId, cam: cam, dpr: pixelRatio);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(pixelRatio);
  BattleRenderer().paint(canvas, size, game, cam, art, RenderClock(t: steps / 60));
  final image = await recorder.endRecording().toImage(
    (size.width * pixelRatio).round(),
    (size.height * pixelRatio).round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('$snapshotDir${Platform.pathSeparator}$name');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
}

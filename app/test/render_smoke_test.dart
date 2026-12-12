import 'dart:io';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/render/battle_renderer.dart';
import 'package:petropavlovsk/render/flags.dart';
import 'package:petropavlovsk/render/scene_art.dart';

import 'support/snapshot.dart' show snapshotDir, snapshotsEnabled;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('все бои рисуются без исключений', () async {
    final data = await loadGameDataFromAssets();
    final renderer = BattleRenderer();
    final clock = RenderClock();
    for (final level in data.levels.list) {
      final game = Game(data, seed: 1)..start(level, freshProfileMap());
      for (var i = 0; i < 300; i++) {
        game.step(1 / 60);
      }
      for (final size in const [Size(844, 390), Size(640, 360), Size(2400, 1080)]) {
        final cam = BattleCamera.forGame(size, game.cfg);
        final art = SceneArt();
        await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 2);
        expect(art.ready, isTrue, reason: level.id);
        clock.t += 0.5;
        renderer.paint(Canvas(PictureRecorder()), size, game, cam, art, clock);
      }
    }
    // 36 заготовок земли (12 боёв × 3 размера): ~26 с, под нагрузкой полного прогона — дольше 30 с
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('корабль с пробоиной и водой в трюме и мёртвый корабль рисуются без исключений', () async {
    final data = await loadGameDataFromAssets();
    final level = data.levels.list[1];
    final game = Game(data, seed: 1)..start(level, freshProfileMap());
    for (var i = 0; i < 1500 && game.ships.isEmpty; i++) {
      game.step(1 / 60);
    }
    expect(game.ships, isNotEmpty);
    final ship = game.ships.first;
    ship.leaks.add(Leak(x: 0.3, y: -0.2, left: 5, flow: 0.01));
    ship.water = ship.holdArea * 0.5;
    ship.routed = true;
    ship.men = ship.menMax ~/ 2;
    ship.hp = ship.maxHp * 0.4;
    for (var i = 0; i < 30; i++) {
      game.step(1 / 60);
    }
    final dead = game.entities.createShip('frigate', 30, 20);
    game.ships.add(dead);
    dead.alive = false;
    await SharedArt.load();
    final cam = BattleCamera.forGame(const Size(844, 390), game.cfg);
    final art = SceneArt();
    await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 2);
    expect(Flags.images.length, 5);
    BattleRenderer().paint(Canvas(PictureRecorder()), const Size(844, 390), game, cam, art, RenderClock(t: 1));
  });

  test('пушки и ядра: ремонт, выбитая пушка корабля, мёртвая пушка поддержки, бомба, калёное ядро', () async {
    final data = await loadGameDataFromAssets();
    final level = data.levels.list[2];
    final game = Game(data, seed: 1)..start(level, freshProfileMap());
    for (var i = 0; i < 60; i++) {
      game.step(1 / 60);
    }
    final c = game.cannon!;
    c.repair = 5;
    c.repairTotal = 12;
    // без прокачки пушек поддержки нет — ставим две на места крепости, одну выбиваем
    final topY = game.cfg.shore.topY;
    game.fortGuns.add(game.entities.createFortGun(10, topY + 1));
    game.fortGuns.add(game.entities.createFortGun(6, topY + 1)..alive = false);
    final ship = game.entities.createShip('frigate', 30, 20, const ShipOpts(facing: 1));
    game.ships.add(ship);
    expect(ship.cannons, isNotEmpty);
    ship.cannons.first
      ..alive = false
      ..repairTotal = 10
      ..repair = 4;
    ship.cannons.last.hp = ship.cannons.last.maxHp * 0.3;
    final bomb = game.entities.createBall('bomb', 'player', 15, 8, 5, 3, born: game.time);
    bomb.fuseTimer = 0.4;
    game.balls.add(bomb);
    game.balls.add(game.entities.createBall('hot', 'player', 17, 8, 5, 3, born: game.time));
    game.balls.add(game.entities.createBall('shard', 'player', 19, 8, 5, 3, born: game.time)..fade = 0.5);
    await SharedArt.load();
    final cam = BattleCamera.forGame(const Size(844, 390), game.cfg);
    final art = SceneArt();
    await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 2);
    final renderer = BattleRenderer();
    final clock = RenderClock(t: 1);
    renderer.paint(Canvas(PictureRecorder()), const Size(844, 390), game, cam, art, clock);
    // другой масштаб — кэш корпуса пересчитывается
    final cam2 = BattleCamera.forGame(const Size(640, 360), game.cfg);
    renderer.paint(Canvas(PictureRecorder()), const Size(640, 360), game, cam2, art, clock);
  });

  test('частицы: бомба над водой и под водой, пожар, выстрел — без исключений', () async {
    final data = await loadGameDataFromAssets();
    final level = data.levels.get('second-feint')!;
    final game = Game(data, seed: 1)..start(level, freshProfileMap());
    for (var i = 0; i < 60; i++) {
      game.step(1 / 60);
    }
    final ship = game.entities.createShip('frigate', 30, 20, const ShipOpts(facing: 1));
    game.ships.add(ship);
    for (var i = 0; i < 120; i++) {
      game.step(1 / 60);
    }
    final p = ship.hull.position;
    game.ignite(ship, p.x, p.y + 0.6, 1.0);
    game.ignite(ship, p.x + 0.8, p.y + 0.5, 1.0);
    game.playerFire();
    // бомба над водой рядом с кораблём и под водой в стороне
    final wy = game.physics.waterY(p.x);
    final b1 = game.entities.createBall('bomb', 'player', p.x - 3, wy + 1.2, 0, 0, born: game.time);
    game.balls.add(b1);
    game.explode(b1);
    final b2 = game.entities.createBall('bomb', 'player', p.x - 7, wy - 0.8, 0, 0, born: game.time);
    game.balls.add(b2);
    game.explode(b2);
    await SharedArt.load();
    const size = Size(844, 390);
    final cam = BattleCamera.forGame(size, game.cfg);
    final art = SceneArt();
    await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 2);
    final renderer = BattleRenderer();
    for (final steps in const [4, 25, 50]) {
      for (var i = 0; i < steps; i++) {
        game.step(1 / 60);
      }
      final rec = PictureRecorder();
      final canvas = Canvas(rec)..scale(2);
      renderer.paint(canvas, size, game, cam, art, RenderClock(t: game.physics.time));
      final visible = game.particles.list.where((q) => q.delay <= 0).length;
      // ignore: avoid_print
      print('шаг +$steps: частиц ${game.particles.list.length}, видимых $visible');
      expect(game.particles.list, isNotEmpty);
      final pic = rec.endRecording();
      if (snapshotsEnabled) {
        final image = await pic.toImage(1688, 780);
        final bytes = await image.toByteData(format: ImageByteFormat.png);
        final f = File('$snapshotDir/particles_$steps.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes!.buffer.asUint8List());
      }
    }
  });

  test('SceneArt: тот же ключ не пересчитывается, другой — пересчитывается', () async {
    final data = await loadGameDataFromAssets();
    final level = data.levels.list.first;
    final game = Game(data, seed: 1)..start(level, freshProfileMap());
    final art = SceneArt();
    final cam = BattleCamera.forGame(const Size(844, 390), game.cfg);
    await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 2);
    final key = art.key;
    expect(art.matches(cfg: game.cfg, levelId: level.id, cam: cam, dpr: 3), isTrue);
    final cam2 = BattleCamera.forGame(const Size(640, 360), game.cfg);
    expect(art.matches(cfg: game.cfg, levelId: level.id, cam: cam2, dpr: 2), isFalse);
    await art.prepare(cfg: game.cfg, levelId: level.id, cam: cam2, dpr: 2);
    expect(art.key, isNot(key));
  });
}

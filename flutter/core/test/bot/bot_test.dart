import 'dart:convert';

import 'package:core/io.dart';
import 'package:core/src/bot/bot.dart';
import 'package:test/test.dart';

void main() {
  final bot = Bot(loadGameData());

  test('training с полной прокачкой — победа', () {
    expect(bot.run('training', profile: 'max', seed: 1).state, 'win');
  });

  test('то же зерно — тот же результат', () {
    final a = bot.run('training', profile: 'max', seed: 1).toJson();
    final b = bot.run('training', profile: 'max', seed: 1).toJson();
    expect(jsonEncode(b), jsonEncode(a));
    expect(a['seed'], 1);
  });

  test('passive в training', () {
    final r = bot.run('training', passive: true, seed: 1);
    expect(r.passive, isTrue);
    expect(r.powder, 0);
    expect(r.state, isNot('win'));
  });

  test('строка line() — как в вебе', () {
    final r = BotRun(
        id: 'x', passive: false, state: 'win', sunk: '3/3', routed: 1, integrity: 87, allies: null,
        powder: 42, time: 50, accuracy: 60, stars: '111', flooded: 2, ammoLeft: const {}, seed: 1);
    expect(r.line(), 'win 3/3 о1 в2 к87 п42 ★111');
    expect(r.toJson().containsKey('allies'), isFalse);
  });
}

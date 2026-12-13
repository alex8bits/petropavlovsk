import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/touch_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String levels;
  setUpAll(() async => levels = await rootBundle.loadString('packages/core/assets/data/levels.json'));

  test('каждая заменяемая фраза есть в текстах уровней', () {
    for (final (from, _) in touchReplacements) {
      expect(levels.contains(from), isTrue, reason: 'нет в levels.json: «$from»');
    }
  });

  test('после замены нет клавиш и мыши', () {
    final t = touchText(levels);
    for (final bad in ['колесо мыши', 'Пробел', 'Стрелки', 'стрелки ←', '(Q)', 'Q или', 'справа от счётчика']) {
      expect(t.contains(bad), isFalse, reason: 'осталось «$bad»');
    }
  });

  test('бой 1: подсказки про угол, порох и выстрел — для пальца', () {
    expect(touchText('Пробел или кнопка «Огонь!» — выстрел. Цельтесь в ближний щит.'),
        'Кнопка «Огонь!» справа внизу — выстрел. Цельтесь в ближний щит.');
    expect(touchText('На батарею выдали девять тяжёлых ядер (Q): они бьют сильнее'),
        'На батарею выдали девять тяжёлых ядер: они бьют сильнее');
  });
}

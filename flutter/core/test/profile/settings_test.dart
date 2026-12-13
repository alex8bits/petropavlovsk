import 'dart:convert';

import 'package:core/src/profile/settings.dart';
import 'package:core/src/profile/storage.dart';
import 'package:test/test.dart';

void main() {
  test('пустое хранилище — умолчания', () {
    final s = Settings(MemoryStorage())..load();
    expect(s.data, Settings.defaults);
    expect(s.sound, isTrue);
    expect(s.volume, 0.7);
    expect(s.hints, isTrue);
  });

  test('мусор игнорируется', () {
    final st = MemoryStorage()..items[settingsKey] = '{bad';
    expect(Settings(st).load(), Settings.defaults);
    st.items[settingsKey] = '42';
    expect(Settings(st).load(), Settings.defaults);
  });

  test('частичные данные дополняются, лишнее сохраняется', () {
    final st = MemoryStorage()..items[settingsKey] = '{"volume": 0.3, "x": 1}';
    final s = Settings(st)..load();
    expect(s.volume, 0.3);
    expect(s.sound, isTrue);
    expect(s.data['x'], 1);
  });

  test('set пишет JSON и вызывает onChange', () {
    final st = MemoryStorage();
    var calls = 0;
    final s = Settings(st, onChange: () => calls++)..load();
    s.set('volume', 0.5);
    expect(calls, 1);
    expect(s.volume, 0.5);
    expect(jsonDecode(st.items[settingsKey]!), {'sound': true, 'volume': 0.5, 'hints': true});
  });
}

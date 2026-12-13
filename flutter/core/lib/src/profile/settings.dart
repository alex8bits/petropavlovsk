// Настройки игрока (звук, подсказки): перенос `Settings` из js/audio.js.
// Хранятся отдельно от профиля: «Новая кампания» их не стирает.

import 'dart:convert';

import 'storage.dart';

const settingsKey = 'petropavlovsk.settings';

class Settings {
  final Storage storage;

  /// Вызывается после каждого `set` (в вебе — `Sound.applyVolume()`).
  final void Function()? onChange;

  Settings(this.storage, {this.onChange}) : data = {...defaults};

  static const Map<String, Object?> defaults = {
    'sound': true,
    'volume': 0.7,
    'hints': true,
  };

  Map<String, Object?> data;

  Map<String, Object?> load() {
    Object? d;
    try {
      final raw = storage.read(settingsKey);
      d = raw == null ? null : jsonDecode(raw);
    } catch (_) {
      d = null; // нет хранилища или мусор
    }
    data = {
      ...defaults,
      if (d is Map) for (final e in d.entries) e.key.toString(): e.value,
    };
    return data;
  }

  void set(String key, Object? value) {
    data[key] = value;
    try {
      storage.write(settingsKey, jsonEncode(data));
    } catch (_) {
      // не сохранится — не беда
    }
    onChange?.call();
  }

  bool get sound => data['sound'] != false;

  double get volume {
    final v = data['volume'];
    return v is num ? v.toDouble() : 0.7;
  }

  bool get hints => data['hints'] != false;
}

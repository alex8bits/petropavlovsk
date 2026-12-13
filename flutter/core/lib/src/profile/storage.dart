// Хранилище строк по ключу: в вебе — localStorage, в приложении — файл или prefs.

abstract interface class Storage {
  /// Значение по ключу или `null`, если нет (или хранилище недоступно).
  String? read(String key);

  /// `true`, если записано; `false` — не удалось сохранить.
  bool write(String key, String value);
}

/// Хранилище в памяти — для тестов и бота.
class MemoryStorage implements Storage {
  final Map<String, String> items = {};

  @override
  String? read(String key) => items[key];

  @override
  bool write(String key, String value) {
    items[key] = value;
    return true;
  }
}

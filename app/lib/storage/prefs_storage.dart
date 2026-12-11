/// Хранилище на `shared_preferences`: чтение из кэша, запись в фоне.
library;

import 'package:core/core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PrefsStorage implements Storage {
  PrefsStorage._(this._cache, this.onError);

  final SharedPreferencesWithCache _cache;

  /// Вызывается, если запись не удалась.
  void Function(Object error)? onError;

  static Future<PrefsStorage> create({void Function(Object error)? onError}) async {
    final cache = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {saveKey, settingsKey},
      ),
    );
    return PrefsStorage._(cache, onError);
  }

  @override
  String? read(String key) => _cache.getString(key);

  @override
  bool write(String key, String value) {
    _cache.setString(key, value).catchError((Object e) {
      onError?.call(e);
    });
    return true;
  }
}

// Слияние конфигов: `deepMerge` и копирование JSON-значений (как structuredClone в вебе).

/// Глубокая копия карт и списков (результат изменяемый); скаляры — как есть.
Object? jsonClone(Object? v) {
  if (v is Map) {
    return <String, Object?>{
      for (final e in v.entries) e.key as String: jsonClone(e.value),
    };
  }
  if (v is List) return <Object?>[for (final x in v) jsonClone(x)];
  return v;
}

/// Как `deepMerge` в `js/levels.js`: вложенные карты сливаются, всё остальное
/// (скаляры, `null`, списки) заменяется копией. Меняет и возвращает [dst].
Map<String, Object?> deepMerge(Map<String, Object?> dst, Map<String, Object?>? src) {
  if (src == null) return dst;
  for (final e in src.entries) {
    final v = e.value;
    final d = dst[e.key];
    if (v is Map && d is Map) {
      deepMerge(d as Map<String, Object?>, v as Map<String, Object?>);
    } else {
      dst[e.key] = jsonClone(v);
    }
  }
  return dst;
}

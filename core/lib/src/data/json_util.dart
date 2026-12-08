// Мелкие помощники разбора JSON (внутренние, не экспортируются).

double numD(Object? v) => (v as num).toDouble();

double? numDOpt(Object? v) => v == null ? null : (v as num).toDouble();

Map<String, Object?> mapOf(Object? v) =>
    Map<String, Object?>.from(v as Map<Object?, Object?>);

/// Ключи карты [j], которых нет в [known].
Map<String, Object?> extraOf(Map<String, Object?> j, Set<String> known) => {
      for (final e in j.entries)
        if (!known.contains(e.key)) e.key: e.value,
    };

/// Глубокое сравнение JSON-значений: карты — без учёта порядка ключей,
/// числа — по значению (с допуском [tol]), списки — по порядку.
bool jsonDeepEquals(Object? a, Object? b, {double tol = 0}) =>
    firstDiff(a, b, tol: tol) == null;

/// Путь и значения первого отличия или `null`, если значения равны (как в [jsonDeepEquals]).
String? firstDiff(Object? a, Object? b, {double tol = 0, String path = r'$'}) {
  if (a is num && b is num) {
    return (a == b || (a - b).abs() <= tol) ? null : '$path: $a != $b';
  }
  if (a is Map && b is Map) {
    for (final k in a.keys) {
      if (!b.containsKey(k)) return '$path.$k: нет во втором';
    }
    for (final k in b.keys) {
      if (!a.containsKey(k)) return '$path.$k: нет в первом';
    }
    for (final k in a.keys) {
      final d = firstDiff(a[k] as Object?, b[k] as Object?, tol: tol, path: '$path.$k');
      if (d != null) return d;
    }
    return null;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return '$path: длина ${a.length} != ${b.length}';
    for (var i = 0; i < a.length; i++) {
      final d = firstDiff(a[i] as Object?, b[i] as Object?, tol: tol, path: '$path[$i]');
      if (d != null) return d;
    }
    return null;
  }
  return a == b ? null : '$path: $a != $b';
}

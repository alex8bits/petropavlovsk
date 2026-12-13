/// Ссылка на функцию из веб-версии: `{"$fn": id, "src": исходник}`.
class FnRef {
  final String id;
  final String src;

  const FnRef(this.id, this.src);

  /// Разбирает `{"$fn": ...}`; для всего остального возвращает `null`.
  static FnRef? tryParse(Object? v) {
    if (v is Map<String, Object?> && v.containsKey(r'$fn')) {
      return FnRef(v[r'$fn'] as String, (v['src'] as String?) ?? '');
    }
    return null;
  }
}

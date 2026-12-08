// Числа и склонения, как в веб-версии: `lerp`, `fmtNum` — js/profile.js,
// `plural` — js/screens.js.

/// Линейный шаг между значениями уровня 0 и высшего: `a + (b − a) × lvl / max`.
/// Порядок операций тот же, что в JS (иначе округление на последнем знаке может разойтись).
double lerp(num a, num b, num lvl, num max) =>
    a.toDouble() + (b - a) * lvl / max;

/// Как `Math.round`: половина вверх, −2,5 → −2 (в отличие от `num.round()`).
int jsRound(double x) => (x + 0.5).floorToDouble().toInt();

/// Число для текста: [digits] знаков после запятой, без хвостовых нулей, с запятой.
/// `fmtNum(2.5)` → «2,5», `fmtNum(12, 2)` → «12», `fmtNum(-0.04)` → «0».
///
/// `toStringAsFixed` округляет ничьи от нуля, как `Number.prototype.toFixed` (проверено
/// эталоном `test/reference/workshop.json`, записи fmtNum).
String fmtNum(num x, [int digits = 1]) {
  var s = x.toDouble().toStringAsFixed(digits);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  if (s == '-0') s = '0';
  return s.replaceAll('.', ',');
}

/// Склонение: `plural(3, 'корабль', 'корабля', 'кораблей')`.
/// [n] — неотрицательное (для отрицательных остатки в Dart и JS различаются).
String plural(int n, String one, String few, String many) {
  final m10 = n % 10;
  final m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

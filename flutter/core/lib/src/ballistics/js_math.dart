/// Математика с семантикой JS (V8), где Dart считает иначе.
library;

import 'dart:math' as math;

/// `Math.hypot(x, y)` как в V8 (`src/builtins/math.tq`, `MathHypot`): деление на максимум
/// и сумма квадратов с компенсацией Кэхэна — не `sqrt(x*x + y*y)`.
double jsHypot(double x, double y) {
  final ax = x.abs(), ay = y.abs();
  final xNaN = x.isNaN, yNaN = y.isNaN;
  var max = 0.0;
  if (!xNaN && ax > max) max = ax;
  if (!yNaN && ay > max) max = ay;
  // В V8 сначала бесконечность, потом NaN
  if (max == double.infinity) return double.infinity;
  if (xNaN || yNaN) return double.nan;
  if (max == 0) return 0;
  var sum = 0.0, comp = 0.0;
  for (final v in [ax, ay]) {
    final n = v / max;
    final summand = n * n - comp;
    final prelim = sum + summand;
    comp = (prelim - sum) - summand;
    sum = prelim;
  }
  return math.sqrt(sum) * max;
}

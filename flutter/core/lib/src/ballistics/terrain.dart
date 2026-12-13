/// Рельеф берега без физики: `Entities.groundPoints` / `groundY` (js/entities.js).
library;

import '../config/game_config.dart';

/// Точка или вектор в метрах (как `{x, y}` в JS).
typedef Vec = ({double x, double y});

class Terrain {
  /// Вершины рельефа слева направо: из `shore.profile` или прежний берег (ровная часть, склон, дно).
  final List<Vec> points;

  Terrain(GameConfig c) : points = _points(c);

  static List<Vec> _points(GameConfig c) {
    final s = c.shore;
    final profile = s.profile;
    if (profile != null) return [for (final p in profile) (x: p[0], y: p[1])];
    final seabed = c.water.seabedY;
    return [
      (x: -3.0, y: s.topY),
      (x: s.edgeX, y: s.topY),
      (x: s.slopeEndX, y: seabed),
      (x: 90.0, y: seabed),
    ];
  }

  /// Высота рельефа в точке x (линейная интерполяция; за краями — высота крайней точки).
  double groundY(double x) {
    final pts = points;
    if (x <= pts[0].x) return pts[0].y;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (x <= b.x) return b.x > a.x ? a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) : b.y;
    }
    return pts[pts.length - 1].y;
  }
}

import 'dart:math' as math;
import 'dart:ui';

import 'package:core/core.dart';

/// Камера веба (`js/render.js`): мир `worldW × worldH` м вписан в экран по центру,
/// ось Y вверх, `bottom` — нижняя граница мира.
class BattleCamera {
  BattleCamera(
    this.size, {
    this.worldW = 48,
    this.worldH = 27,
    this.bottom = -5.5,
  }) : scale = math.min(size.width / worldW, size.height / worldH),
       left =
           (size.width -
               worldW * math.min(size.width / worldW, size.height / worldH)) /
           2,
       top =
           (size.height -
               worldH * math.min(size.width / worldW, size.height / worldH)) /
           2;

  factory BattleCamera.forGame(Size size, GameConfig cfg) => BattleCamera(
    size,
    worldW: cfg.world.width,
    worldH: cfg.world.height,
    bottom: cfg.world.bottom,
  );

  final Size size;
  final double worldW, worldH, bottom;

  /// Пикселей на метр.
  final double scale;

  /// Отступы мира от краёв экрана, px.
  final double left, top;

  /// Мир → экран.
  double sx(double x) => left + x * scale;
  double sy(double y) => top + (bottom + worldH - y) * scale;
  Offset p(double x, double y) => Offset(sx(x), sy(y));

  /// Экран → мир.
  double wx(double px) => (px - left) / scale;
  double wy(double py) => bottom + worldH - (py - top) / scale;

  /// Видимая полоса мира.
  double get minX => wx(0);
  double get maxX => wx(size.width);
  double get minY => wy(size.height);
  double get maxY => wy(0);
}

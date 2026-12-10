/// Типы данных для кирпичей и плавучести.
library;

import 'package:forge2d/forge2d.dart';

import 'physics_config.dart';

/// Точка многоугольника (как `{x, y}` в JS).
class Pt {
  final double x, y;
  const Pt(this.x, this.y);
}

/// Точка плавучести: локальная точка и площадь кусочка корпуса.
class BuoyPoint {
  final double x, y, a;
  const BuoyPoint(this.x, this.y, this.a);
}

/// Прямоугольник кирпича для `Physics.buildBricks` (центр, размеры).
class BrickRect {
  final double x, y, w, h;
  final String? tag;

  /// Индексы досок, с которыми эту приварить явно.
  final List<int>? weld;
  final int? mastIndex;
  final int? section;
  final String? decor;
  const BrickRect(
    this.x,
    this.y,
    this.w,
    this.h, {
    this.tag,
    this.weld,
    this.mastIndex,
    this.section,
    this.decor,
  });
}

class Brick {
  final String kind = 'brick';
  final Body body;
  final double w, h;
  final BrickMaterial material;
  double hp, maxHp;
  Object? owner;
  final Set<Joint> joints = {};
  bool alive = true;

  /// Сколько секунд кирпич в воде (`br.wet` в `Game.step`).
  double wet = 0;

  /// Оттенок кирпича для рисунка: 0,85…1,15 (1 — без разброса).
  double shade = 1;

  /// Мировая позиция при постройке.
  Vector2 home;
  String? tag;

  /// Место относительно корпуса (если есть рама).
  Pt? localHome;

  Object? mast;
  int? section;
  Joint? downJoint;
  String? decor;

  Brick({
    required this.body,
    required this.w,
    required this.h,
    required this.material,
    required this.hp,
    required this.maxHp,
    required this.home,
    this.owner,
    this.tag,
    this.localHome,
  });
}

class JointData {
  final Brick a;
  final Brick? b;
  bool broken = false;
  JointData(this.a, this.b);
}

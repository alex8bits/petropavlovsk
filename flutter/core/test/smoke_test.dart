import 'package:forge2d/forge2d.dart';
import 'package:test/test.dart';

void main() {
  test('forge2d world steps without bodies', () {
    final world = World(Vector2(0, -9.8));
    world.stepDt(1 / 60);
    expect(world.bodies.isEmpty, isTrue);
  });
}

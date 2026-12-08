import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  test('S1: кладка кладбища не рвётся', () {
    expect(runScenario('S1', seed: 1)['jointsBroken'], 0);
  });

  test('S2: один и тот же seed даёт одинаковый результат', () {
    expect(runScenario('S2', seed: 1), runScenario('S2', seed: 1));
  });

  test('runAll: формат JSON', () {
    final r = runAll(['S1']);
    expect(r['engine'], probeEngine);
    final s1 = (r['scenarios'] as Map)['S1'] as Map;
    expect(s1['runs'], isA<List<Object?>>());
    expect((s1['runs'] as List).length, 1);
    expect(s1['mean'], isA<Map<String, num>>());
  });
}

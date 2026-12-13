import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/asset_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('данные игры грузятся из ассетов', () async {
    final data = await loadGameDataFromAssets();
    expect(data.levels.list.length, 12);
    expect(data.levels.get('training'), isNotNull);
  });
}

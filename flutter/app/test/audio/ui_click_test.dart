import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/ui/iron/iron.dart';
import 'package:petropavlovsk/ui/iron/ui_sound.dart';

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: Material(type: MaterialType.transparency, child: child),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int clicks;
  setUp(() {
    clicks = 0;
    UiSound.onClick = () => clicks++;
  });
  tearDown(() => UiSound.onClick = null);

  testWidgets('нажатие кнопки щёлкает и вызывает onTap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(IronButton(label: 'ОК', onTap: () => taps++)));
    await tester.tap(find.text('ОК'));
    await tester.pump();
    expect(clicks, 1);
    expect(taps, 1);
  });

  testWidgets('недоступная кнопка не щёлкает', (tester) async {
    await tester.pumpWidget(_host(IronButton(label: 'ОК', onTap: () {}, enabled: false)));
    await tester.tap(find.text('ОК'));
    await tester.pump();
    expect(clicks, 0);
  });

  testWidgets('переключатель щёлкает при нажатии', (tester) async {
    bool? changed;
    await tester.pumpWidget(_host(IronSwitch(value: false, onChanged: (v) => changed = v)));
    await tester.tap(find.byType(IronSwitch));
    await tester.pump();
    expect(clicks, 1);
    expect(changed, true);
  });

  testWidgets('выбор из нескольких щёлкает при нажатии', (tester) async {
    int? picked;
    await tester.pumpWidget(_host(SegToggle(
      options: const ['один', 'два'],
      selected: 0,
      onSelect: (i) => picked = i,
    )));
    await tester.tap(find.text('два'));
    await tester.pump();
    expect(clicks, 1);
    expect(picked, 1);
  });

  testWidgets('без обработчика звука нажатие не падает', (tester) async {
    UiSound.onClick = null;
    var taps = 0;
    await tester.pumpWidget(_host(IronButton(label: 'ОК', onTap: () => taps++)));
    await tester.tap(find.text('ОК'));
    await tester.pump();
    expect(taps, 1);
  });
}

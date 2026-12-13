/// Набор «Чугун»: цвета, стили текста, зерно отливки и общие приёмы рисования
/// (по css/ui.css веб-версии).
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

abstract final class IronTheme {
  static const text = Color(0xFFF2F0EA);
  static const muted = Color(0x9EF2F0EA); // rgba(242,240,234,.62)
  static const powder = Color(0xFFC99A52);
  static const win = Color(0xFF9BE37F);
  static const lose = Color(0xFFFF7B6B);
  static const gold = Color(0xFFD7B56A); // --steel: позолота
  static const star = Color(0xFFE2B955);
  static const plateText = Color(0xFFE6E8EA);

  static const titleFont = 'OldStandardTT';
  static const textFont = 'PTSerif';

  static const plateGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF41474E), Color(0xFF272C31), Color(0xFF1F2327)],
    stops: [0, 0.6, 1],
  );
  static const ironBtn = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF5D646B), Color(0xFF3A4046), Color(0xFF2C3136)],
    stops: [0, 0.5, 1],
  );
  static const enamel = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFB8432F), Color(0xFF8F2A1B), Color(0xFF6C1D12)],
    stops: [0, 0.55, 1],
  );
  /// Плита строки боя и карточки раздела.
  static const rowPlate = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF474E55), Color(0xFF30353A)],
  );
  static const goldFill = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF0D48A), Color(0xFFB48A35)],
  );
  static const slot = Color(0xFF15181B);

  static const _letterShadows = [
    Shadow(offset: Offset(0, -1), color: Color(0xFF000000)),
    Shadow(offset: Offset(0, 1), color: Color(0x1FFFFFFF)),
  ];

  static const h1 = TextStyle(
    fontFamily: titleFont, fontSize: 40, letterSpacing: 0.8, color: text, shadows: _letterShadows,
  );
  static const h2 = TextStyle(
    fontFamily: titleFont, fontSize: 28, letterSpacing: 1.12, color: Color(0xFFD5DADD), shadows: _letterShadows,
  );
  /// Заголовок раздела: вызывающий сам переводит текст в верхний регистр.
  static const h3 = TextStyle(
    fontFamily: titleFont, fontSize: 14, letterSpacing: 1.68, color: gold, shadows: _letterShadows,
  );
  static const body = TextStyle(
    fontFamily: textFont, fontSize: 16, height: 1.45, color: text, fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  );
  static const sub = TextStyle(
    fontFamily: textFont, fontSize: 16, height: 1.45, color: muted, fontStyle: FontStyle.italic,
    decoration: TextDecoration.none,
  );
  static const note = TextStyle(
    fontFamily: textFont, fontSize: 14, height: 1.45, color: muted, decoration: TextDecoration.none,
  );
  static const small = TextStyle(
    fontFamily: textFont, fontSize: 13, height: 1.45, color: muted, decoration: TextDecoration.none,
  );

  /// Стиль подписи кнопки.
  static TextStyle button({bool primary = false, bool danger = false}) => TextStyle(
        fontFamily: titleFont,
        fontWeight: FontWeight.w700,
        fontSize: 15,
        letterSpacing: 2.1,
        height: 1.2,
        decoration: TextDecoration.none,
        color: primary ? const Color(0xFFFBE9DC) : (danger ? const Color(0xFFFF9C8A) : const Color(0xFFE3E6E8)),
        shadows: primary
            ? const [
                Shadow(offset: Offset(0, -1), color: Color(0xFF3A0C06)),
                Shadow(offset: Offset(0, 1), color: Color(0x33FFD2BE)),
              ]
            : const [
                Shadow(offset: Offset(0, -1), color: Color(0xFF000000)),
                Shadow(offset: Offset(0, 1), color: Color(0x24FFFFFF)),
              ],
      );

  /// Низкий экран (телефон боком): отступы и пояснения меньше.
  static bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).height < 520;

  // ---- зерно отливки ----

  static ui.Image? _grain;
  static Future<ui.Image>? _grainLoading;

  /// Загруженное зерно, если уже есть.
  static ui.Image? get grainOrNull => _grain;

  /// Плитка зерна (540 px = 180 логических); грузится один раз.
  static Future<ui.Image> loadGrain({AssetBundle? bundle}) {
    final ready = _grain;
    if (ready != null) return Future.value(ready);
    return _grainLoading ??= () async {
      final data = await (bundle ?? rootBundle).load('assets/ui/grain.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      return _grain = frame.image;
    }();
  }

  /// Шейдер зерна: плитка 1/3 от пикселей.
  static ui.Shader? grainShader() {
    final g = _grain;
    if (g == null) return null;
    return _grainShader ??= ui.ImageShader(g, TileMode.repeated, TileMode.repeated,
        Float64List.fromList(Matrix4.diagonal3Values(1 / 3, 1 / 3, 1).storage),
        filterQuality: FilterQuality.medium);
  }

  static ui.Shader? _grainShader;
}

/// Строит дочерний виджет, когда зерно загрузилось (до того — без зерна).
class GrainBuilder extends StatefulWidget {
  const GrainBuilder({super.key, required this.builder});
  final Widget Function(BuildContext context, bool grain) builder;

  @override
  State<GrainBuilder> createState() => _GrainBuilderState();
}

class _GrainBuilderState extends State<GrainBuilder> {
  @override
  void initState() {
    super.initState();
    if (IronTheme.grainOrNull == null) {
      IronTheme.loadGrain().then((_) {
        if (mounted) setState(() {});
      }, onError: (_) {});
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, IronTheme.grainOrNull != null);
}

// ---- приёмы рисования ----

/// Внутренняя тень CSS `inset dx dy blur spread color`: клип по [r], заливка
/// «рамки» между большим прямоугольником и сдвинутой дырой.
void ironInset(Canvas canvas, RRect r,
    {double dx = 0, double dy = 0, double blur = 0, double spread = 0, required Color color}) {
  canvas.save();
  canvas.clipRRect(r);
  final hole = r.deflate(spread).shift(Offset(dx, dy));
  final path = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(r.outerRect.inflate(blur + spread.abs() + dx.abs() + dy.abs() + 8))
    ..addRRect(hole);
  final paint = Paint()..color = color;
  if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2);
  canvas.drawPath(path, paint);
  canvas.restore();
}

/// Внешняя тень CSS `dx dy blur spread color`.
void ironDrop(Canvas canvas, RRect r,
    {double dx = 0, double dy = 0, double blur = 0, double spread = 0, required Color color}) {
  final paint = Paint()..color = color;
  if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2);
  canvas.drawRRect(r.inflate(spread).shift(Offset(dx, dy)), paint);
}

/// Крупная заклёпка (`--rivet`): радиус 4,8.
void ironRivet(Canvas canvas, Offset c, {bool small = false}) {
  final rad = small ? 3.8 : 4.8;
  final colors = small
      ? const [Color(0xFFC7CDD1), Color(0xFFC7CDD1), Color(0xFF5D656B), Color(0xFF1C1F22), Color(0x001C1F22)]
      : const [Color(0xFFE0E4E7), Color(0xFFE0E4E7), Color(0xFF7A828A), Color(0xFF23272B), Color(0x0023272B)];
  final stops = small ? const [0.0, 1 / 3.8, 2.2 / 3.8, 3.3 / 3.8, 1.0] : const [0.0, 1.2 / 4.8, 2.6 / 4.8, 4.2 / 4.8, 1.0];
  final paint = Paint()
    ..shader = ui.Gradient.radial(c, rad, colors, stops);
  canvas.drawCircle(c, rad, paint);
}

/// Заливка градиентом + зерно (если загружено).
void ironFill(Canvas canvas, RRect r, Gradient gradient, {bool grain = true}) {
  canvas.drawRRect(r, Paint()..shader = gradient.createShader(r.outerRect));
  final g = grain ? IronTheme.grainShader() : null;
  if (g != null) canvas.drawRRect(r, Paint()..shader = g);
}

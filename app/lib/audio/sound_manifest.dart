/// Манифест звуков (`assets/sounds/manifest.json`, пишет `tools/export-sfx.js` веб-репозитория).
library;

import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle;

num _num(Map m, String key, String path) {
  final v = m[key];
  if (v is! num) throw FormatException('$path.$key: ожидалось число');
  return v;
}

String _str(Map m, String key, String path) {
  final v = m[key];
  if (v is! String) throw FormatException('$path.$key: ожидалась строка');
  return v;
}

Map _map(Object? v, String path) {
  if (v is! Map) throw FormatException('$path: ожидался объект');
  return v;
}

/// Один вариант звука: сухой файл и (необязательный) запечённый хвост эха.
class SoundVariant {
  const SoundVariant({required this.dry, this.wet, required this.dur});

  final String dry;
  final String? wet;

  /// Длина сухого файла, с.
  final double dur;

  factory SoundVariant.fromJson(Object? j, String path) {
    final m = _map(j, path);
    final wet = m['wet'];
    if (wet != null && wet is! String) throw FormatException('$path.wet: ожидалась строка или null');
    return SoundVariant(dry: _str(m, 'dry', path), wet: wet as String?, dur: _num(m, 'dur', path).toDouble());
  }
}

/// Событие: громкость `gainA + gainB·p`, доля эха, минимальный интервал, варианты.
class SoundEventDef {
  const SoundEventDef({
    required this.gainA,
    required this.gainB,
    required this.wet,
    required this.gap,
    required this.variants,
  });

  final double gainA, gainB, wet, gap;
  final List<SoundVariant> variants;

  factory SoundEventDef.fromJson(Object? j, String path) {
    final m = _map(j, path);
    final g = _map(m['gain'], '$path.gain');
    final v = m['variants'];
    if (v is! List || v.isEmpty) throw FormatException('$path.variants: ожидался непустой список');
    return SoundEventDef(
      gainA: _num(g, 'a', '$path.gain').toDouble(),
      gainB: _num(g, 'b', '$path.gain').toDouble(),
      wet: _num(m, 'wet', path).toDouble(),
      gap: _num(m, 'gap', path).toDouble(),
      variants: List.unmodifiable([
        for (var i = 0; i < v.length; i++) SoundVariant.fromJson(v[i], '$path.variants[$i]'),
      ]),
    );
  }
}

/// Прибой: две петли и параметры громкости (`Sound.updateAmbient`).
class AmbientDef {
  const AmbientDef({
    required this.low,
    required this.hiss,
    required this.lowGain,
    required this.hissGain,
    required this.maxLevel,
    required this.smooth,
    required this.pauseFactor,
    required this.waveNorm,
  });

  final String low, hiss;
  final double lowGain, hissGain, maxLevel, smooth, pauseFactor, waveNorm;

  factory AmbientDef.fromJson(Object? j, String path) {
    final m = _map(j, path);
    double n(String k) => _num(m, k, path).toDouble();
    return AmbientDef(
      low: _str(m, 'low', path),
      hiss: _str(m, 'hiss', path),
      lowGain: n('lowGain'),
      hissGain: n('hissGain'),
      maxLevel: n('maxLevel'),
      smooth: n('smooth'),
      pauseFactor: n('pauseFactor'),
      waveNorm: n('waveNorm'),
    );
  }
}

class SoundManifest {
  const SoundManifest({
    required this.version,
    required this.pan,
    required this.variationRate,
    required this.variationGain,
    required this.edgeCutoff,
    required this.edgeWet,
    required this.events,
    required this.ambient,
  });

  final int version;

  /// Предел панорамы: `pan = pan · u`.
  final double pan;

  /// Разброс скорости и громкости (доля).
  final double variationRate, variationGain;

  /// Срез к краю поля, Гц, и добавка эха к краю.
  final double edgeCutoff, edgeWet;

  final Map<String, SoundEventDef> events;
  final AmbientDef ambient;

  factory SoundManifest.fromJson(Map j) {
    final var_ = _map(j['variation'], 'variation');
    final edge = _map(j['edge'], 'edge');
    final ev = _map(j['events'], 'events');
    return SoundManifest(
      version: _num(j, 'version', '').toInt(),
      pan: _num(j, 'pan', '').toDouble(),
      variationRate: _num(var_, 'rate', 'variation').toDouble(),
      variationGain: _num(var_, 'gain', 'variation').toDouble(),
      edgeCutoff: _num(edge, 'cutoff', 'edge').toDouble(),
      edgeWet: _num(edge, 'wet', 'edge').toDouble(),
      events: Map.unmodifiable({
        for (final e in ev.entries) e.key as String: SoundEventDef.fromJson(e.value, 'events.${e.key}'),
      }),
      ambient: AmbientDef.fromJson(j['ambient'], 'ambient'),
    );
  }

  static Future<SoundManifest> load(AssetBundle bundle, {String dir = 'assets/sounds/'}) async {
    final text = await bundle.loadString('${dir}manifest.json');
    final j = json.decode(text);
    if (j is! Map) throw const FormatException('manifest.json: ожидался объект');
    return SoundManifest.fromJson(j);
  }
}

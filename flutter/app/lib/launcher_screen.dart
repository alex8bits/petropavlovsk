import 'package:core/core.dart';
import 'package:flutter/material.dart';

import 'app_controller.dart';
import 'probe_screen.dart';

/// Выбранные в лаунчере параметры боя.
class BattleOptions {
  final GameData data;

  /// `'zero'` — без прокачки, `'max'` — полная.
  final String profile;
  final bool hints;
  final bool showPerf;

  const BattleOptions({
    required this.data,
    required this.profile,
    required this.hints,
    required this.showPerf,
  });

  Map<String, Object?> profileMap() =>
      profile == 'max' ? maxedProfileMap(data.workshop) : freshProfileMap();
}

/// Служебный экран «Выбор боя».
class LauncherScreen extends StatefulWidget {
  final AppController controller;
  const LauncherScreen(this.controller, {super.key});

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen> {
  String _profile = 'zero';
  bool _hints = true;
  bool _showPerf = false;

  @override
  Widget build(BuildContext context) {
    final levels = widget.controller.data.levels.list;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Выбор боя'),
        leading: BackButton(onPressed: widget.controller.openSettings),
      ),
      body: SafeArea(
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  for (final l in levels)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            alignment: Alignment.centerLeft,
                          ),
                          onPressed: () => widget.controller.startDebugBattle(
                            l,
                            BattleOptions(
                              data: widget.controller.data,
                              profile: _profile,
                              hints: _hints,
                              showPerf: _showPerf,
                            ).profileMap(),
                            hints: _hints,
                            showPerf: _showPerf,
                          ).catchError((Object e, StackTrace st) =>
                              FlutterError.reportError(FlutterErrorDetails(
                                  exception: e, stack: st))),
                          child: Text('${l.n}. ${l.title}'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  const Text('Профиль'),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'zero', label: Text('без прокачки')),
                      ButtonSegment(value: 'max', label: Text('полная')),
                    ],
                    selected: {_profile},
                    onSelectionChanged: (s) => setState(() => _profile = s.first),
                  ),
                  SwitchListTile(
                    title: const Text('Подсказки'),
                    value: _hints,
                    onChanged: (v) => setState(() => _hints = v),
                  ),
                  SwitchListTile(
                    title: const Text('Показывать FPS'),
                    value: _showPerf,
                    onChanged: (v) => setState(() => _showPerf = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ProbeScreen(),
                        ),
                      ),
                      child: const Text('Проба физики'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/asset_data.dart';
import 'app_controller.dart';
import 'app_shell.dart';
import 'storage/prefs_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final data = await loadGameDataFromAssets();
  final storage = await PrefsStorage.create(onError: (e) => debugPrint('Не удалось записать: $e'));
  final profile = Profile(data, storage, onWarn: debugPrint)..load();
  final settings = Settings(storage)..load();
  runApp(PetropavlovskApp(AppController(data: data, profile: profile, settings: settings)));
}

class PetropavlovskApp extends StatelessWidget {
  final AppController controller;
  const PetropavlovskApp(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Петропавловск',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: AppShell(controller),
    );
  }
}

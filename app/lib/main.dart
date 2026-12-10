import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/asset_data.dart';
import 'launcher_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final data = await loadGameDataFromAssets();
  runApp(PetropavlovskApp(data));
}

class PetropavlovskApp extends StatelessWidget {
  final GameData data;
  const PetropavlovskApp(this.data, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Петропавловск',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: LauncherScreen(data),
    );
  }
}

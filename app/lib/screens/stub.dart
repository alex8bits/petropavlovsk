import 'package:flutter/material.dart';

/// Каркас экрана-заглушки: заголовок и колонка кнопок.
class StubScaffold extends StatelessWidget {
  const StubScaffold({super.key, required this.name, required this.children});

  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: const TextStyle(color: Colors.white, fontSize: 24)),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

Widget stubButton(String text, VoidCallback onTap) => TextButton(onPressed: onTap, child: Text(text));

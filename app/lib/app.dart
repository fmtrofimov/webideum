import 'package:flutter/material.dart';
import 'screens/workspace_screen.dart';

class WebIdeumApp extends StatelessWidget {
  const WebIdeumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WebIdeum',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E1E1E),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF1E1E1E),
        useMaterial3: false,
      ),
      home: const WorkspaceScreen(),
    );
  }
}

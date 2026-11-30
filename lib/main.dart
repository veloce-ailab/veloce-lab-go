import 'package:flutter/material.dart';

import 'screens/app_shell.dart';
import 'services/instance_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VeloceLabGoApp());
}

class VeloceLabGoApp extends StatefulWidget {
  const VeloceLabGoApp({super.key});

  @override
  State<VeloceLabGoApp> createState() => _VeloceLabGoAppState();
}

class _VeloceLabGoAppState extends State<VeloceLabGoApp> {
  late final InstanceController _controller;

  @override
  void initState() {
    super.initState();
    _controller = InstanceController();
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Veloce Lab Go',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: ThemeMode.dark,
      home: AppShell(controller: _controller),
    );
  }
}

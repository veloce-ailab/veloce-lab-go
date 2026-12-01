import 'package:flutter/material.dart';

import 'screens/app_shell.dart';
import 'services/chat_controller.dart';
import 'services/instance_controller.dart';
import 'services/session_terminal_controller.dart';
import 'services/settings_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppTheme.loadPrimary();
  runApp(const VeloceLabGoApp());
}

class VeloceLabGoApp extends StatefulWidget {
  const VeloceLabGoApp({super.key});

  @override
  State<VeloceLabGoApp> createState() => _VeloceLabGoAppState();
}

class _VeloceLabGoAppState extends State<VeloceLabGoApp> {
  late final InstanceController _controller;
  late final ChatController _chatController;
  late final SessionTerminalController _terminalController;
  late final SettingsController _settingsController;

  @override
  void initState() {
    super.initState();
    _controller = InstanceController();
    _chatController = ChatController(instanceController: _controller);
    _terminalController = SessionTerminalController();
    _settingsController = SettingsController(chatController: _chatController);
    _controller.initialize();
  }

  @override
  void dispose() {
    _settingsController.dispose();
    _terminalController.dispose();
    _chatController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppTheme.primaryNotifier,
        AppTheme.themeModeNotifier,
        AppTheme.localeNotifier,
      ]),
      builder: (context, _) => _buildApp(
        AppTheme.primarySeed,
        AppTheme.themeMode,
        AppTheme.localeCode,
      ),
    );
  }

  Widget _buildApp(Color color, ThemeMode mode, String localeCode) {
    return MaterialApp(
      key: ValueKey('${color.toARGB32()}_${mode.name}_$localeCode'),
      title: 'Veloce Lab Go',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: mode,
      locale: Locale(localeCode),
      home: AppShell(
        controller: _controller,
        chatController: _chatController,
        sessionTerminalController: _terminalController,
        settingsController: _settingsController,
      ),
    );
  }
}

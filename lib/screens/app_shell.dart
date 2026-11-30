import 'package:flutter/material.dart';

import '../models/instance_state.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import 'chat_home_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';
import 'terminal_screen.dart';
import 'workspace_webview_screen.dart';

class AppShell extends StatefulWidget {
  final InstanceController controller;
  final ChatController chatController;

  const AppShell({
    super.key,
    required this.controller,
    required this.chatController,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey<WorkspaceWebViewScreenState> _workspaceKey =
      GlobalKey<WorkspaceWebViewScreenState>();

  bool _showingWebUi = false;
  bool _forceShowSetup = false;
  bool _dismissedInitialSetup = false;

  @override
  void initState() {
    super.initState();
    widget.controller.onWorkspaceReady = () {
      if (mounted) {
        widget.chatController.syncAll();
      }
    };
  }

  void _openWebUi() {
    setState(() {
      _showingWebUi = true;
      _forceShowSetup = false;
    });
    _workspaceKey.currentState?.loadHomeUrl();
  }

  void _returnToChatHome() {
    setState(() {
      _showingWebUi = false;
      _forceShowSetup = false;
    });
    widget.chatController.syncAll();
  }

  void _openSettingsPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => SettingsScreen(
          controller: widget.controller,
          chatController: widget.chatController,
          onOpenTerminal: () {
            Navigator.of(ctx).pop();
            _openTerminalPage();
          },
          onEnvironmentReset: () {
            Navigator.of(ctx).popUntil((r) => r.isFirst);
            setState(() {
              _dismissedInitialSetup = false;
              _forceShowSetup = true;
              _showingWebUi = false;
            });
          },
        ),
      ),
    );
  }

  void _openTerminalPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TerminalScreen(controller: widget.controller),
      ),
    );
  }

  void _openInstanceMonitorPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => HomeScreen(
          controller: widget.controller,
          onOpenWorkspace: () {
            Navigator.of(ctx).pop();
            _openWebUi();
          },
          onOpenTerminal: () {
            Navigator.of(ctx).pop();
            _openTerminalPage();
          },
          onOpenSettings: () {
            Navigator.of(ctx).pop();
            _openSettingsPage();
          },
          onOpenSetup: () {
            Navigator.of(ctx).pop();
            setState(() => _forceShowSetup = true);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        if (ctrl.envStage == EnvironmentStage.checking) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('正在检查 PRoot 环境状态...'),
                ],
              ),
            ),
          );
        }

        final shouldShowSetup = _forceShowSetup ||
            (!ctrl.isRemoteMode &&
                !_dismissedInitialSetup &&
                !ctrl.snapshot.isFullyInstalled);

        if (shouldShowSetup) {
          return SetupScreen(
            controller: ctrl,
            onFinished: () {
              setState(() {
                _forceShowSetup = false;
                _dismissedInitialSetup = true;
                _showingWebUi = false;
              });
            },
          );
        }

        // IndexedStack keeps both the native Flutter Chat UI and the WebView
        // warm simultaneously so switching to Web plugins and back is instant.
        return IndexedStack(
          index: _showingWebUi ? 1 : 0,
          children: [
            ChatHomeScreen(
              chatController: widget.chatController,
              instanceController: ctrl,
              onOpenWebUi: _openWebUi,
              onOpenSettings: _openSettingsPage,
              onOpenInstanceMonitor: _openInstanceMonitorPage,
              onOpenTerminal: _openTerminalPage,
            ),
            WorkspaceWebViewScreen(
              key: _workspaceKey,
              controller: ctrl,
              onReturnHome: _returnToChatHome,
              onOpenTerminal: _openTerminalPage,
            ),
          ],
        );
      },
    );
  }
}

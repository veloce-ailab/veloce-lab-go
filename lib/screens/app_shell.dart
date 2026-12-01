import 'package:flutter/material.dart';

import '../models/instance_state.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../services/session_terminal_controller.dart';
import '../services/settings_controller.dart';
import 'chat_home_screen.dart';
import 'home_screen.dart';
import 'session_terminal_screen.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';
import 'terminal_screen.dart';
import 'workspace_webview_screen.dart';

class AppShell extends StatefulWidget {
  final InstanceController controller;
  final ChatController chatController;
  final SessionTerminalController sessionTerminalController;
  final SettingsController settingsController;

  const AppShell({
    super.key,
    required this.controller,
    required this.chatController,
    required this.sessionTerminalController,
    required this.settingsController,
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

  bool _settingsSynced = false;

  @override
  void initState() {
    super.initState();
    widget.controller.onWorkspaceReady = () {
      if (mounted) {
        widget.chatController.syncAll();
        _syncSettings();
        if (widget.controller.config.autoOpenWorkspace && !_showingWebUi) {
          _openWebUi();
        }
      }
    };
    widget.controller.addListener(_onInstanceChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onInstanceChanged);
    super.dispose();
  }

  void _onInstanceChanged() {
    if (widget.controller.httpHealthy && !_settingsSynced) {
      _syncSettings();
    }
    if (!widget.controller.httpHealthy) {
      _settingsSynced = false;
    }
  }

  /// Settings pages read the same session the chat uses, so their state is
  /// refreshed once the backend answers instead of on every page open.
  void _syncSettings() {
    if (_settingsSynced || !widget.controller.httpHealthy) return;
    _settingsSynced = true;
    widget.settingsController.refreshAll();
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
          settingsController: widget.settingsController,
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

  void _openSessionTerminalPage() {
    final workDir = widget.chatController.effectiveWorkspacePath;
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => SessionTerminalScreen(
          terminalController: widget.sessionTerminalController,
          instanceController: widget.controller,
          initialWorkDir: workDir,
        ),
        transitionsBuilder: (_, animation, __, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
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
              sessionTerminalController: widget.sessionTerminalController,
              onOpenWebUi: _openWebUi,
              onOpenSettings: _openSettingsPage,
              onOpenInstanceMonitor: _openInstanceMonitorPage,
              onOpenTerminal: _openTerminalPage,
              onOpenSessionTerminal: _openSessionTerminalPage,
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

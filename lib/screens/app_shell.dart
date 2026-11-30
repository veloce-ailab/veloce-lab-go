import 'package:flutter/material.dart';

import '../models/instance_state.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';
import 'terminal_screen.dart';
import 'workspace_webview_screen.dart';

class AppShell extends StatefulWidget {
  final InstanceController controller;

  const AppShell({
    super.key,
    required this.controller,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey<WorkspaceWebViewScreenState> _workspaceKey =
      GlobalKey<WorkspaceWebViewScreenState>();

  int _tabIndex = 0; // 0: Home, 1: Workspace (WebView), 2: Terminal, 3: Settings
  bool _forceShowSetup = false;
  bool _dismissedInitialSetup = false;

  @override
  void initState() {
    super.initState();
    widget.controller.onWorkspaceReady = () {
      if (mounted && widget.controller.config.autoOpenWorkspace) {
        setState(() => _tabIndex = 1);
        _workspaceKey.currentState?.loadHomeUrl();
      }
    };
  }

  void _goToTab(int index) {
    setState(() {
      _tabIndex = index;
      _forceShowSetup = false;
    });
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
            (!_dismissedInitialSetup && !ctrl.snapshot.isFullyInstalled);

        if (shouldShowSetup) {
          return SetupScreen(
            controller: ctrl,
            onFinished: () {
              setState(() {
                _forceShowSetup = false;
                _dismissedInitialSetup = true;
                _tabIndex = ctrl.snapshot.isFullyInstalled ? 1 : 0;
              });
            },
          );
        }

        final inWorkspace = _tabIndex == 1;

        return Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                controller: ctrl,
                onOpenWorkspace: () {
                  _goToTab(1);
                  _workspaceKey.currentState?.loadHomeUrl();
                },
                onOpenTerminal: () => _goToTab(2),
                onOpenSettings: () => _goToTab(3),
                onOpenSetup: () => setState(() => _forceShowSetup = true),
              ),
              WorkspaceWebViewScreen(
                key: _workspaceKey,
                controller: ctrl,
                onReturnHome: () => _goToTab(0),
                onOpenTerminal: () => _goToTab(2),
              ),
              TerminalScreen(controller: ctrl),
              SettingsScreen(
                controller: ctrl,
                onOpenTerminal: () => _goToTab(2),
                onEnvironmentReset: () {
                  setState(() {
                    _dismissedInitialSetup = false;
                    _forceShowSetup = true;
                    _tabIndex = 0;
                  });
                },
              ),
            ],
          ),
          // Hide bottom NavigationBar while inside the WebView workspace so Veloce Lab
          // gets maximum screen real estate; users return to Home anytime via the top bar / floating pill.
          bottomNavigationBar: inWorkspace
              ? null
              : NavigationBar(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: _goToTab,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(Icons.dashboard_rounded),
                      label: '主页',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        smallSize: 8,
                        backgroundColor: ctrl.httpHealthy
                            ? AppTheme.successGreen
                            : Colors.transparent,
                        child: const Icon(Icons.web_outlined),
                      ),
                      selectedIcon: const Icon(Icons.web_rounded),
                      label: '工作台',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.terminal_outlined),
                      selectedIcon: Icon(Icons.terminal_rounded),
                      label: '终端',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings_rounded),
                      label: '设置',
                    ),
                  ],
                ),
        );
      },
    );
  }
}

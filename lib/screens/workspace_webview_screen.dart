import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../models/instance_state.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class WorkspaceWebViewScreen extends StatefulWidget {
  final InstanceController controller;
  final VoidCallback onReturnHome;
  final VoidCallback onOpenTerminal;

  const WorkspaceWebViewScreen({
    super.key,
    required this.controller,
    required this.onReturnHome,
    required this.onOpenTerminal,
  });

  @override
  State<WorkspaceWebViewScreen> createState() => WorkspaceWebViewScreenState();
}

class WorkspaceWebViewScreenState extends State<WorkspaceWebViewScreen> {
  WebViewController? _webViewController;
  bool _hasLoadedInitialUrl = false;
  bool _isPageLoading = false;
  bool _fullscreen = false;
  int _loadProgress = 0;
  String _currentTitle = 'Veloce Lab';

  @override
  void initState() {
    super.initState();
    _initWebView();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _initWebView() {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B0F19))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) {
              setState(() {
                _loadProgress = progress;
                _isPageLoading = progress < 100;
              });
            }
          },
          onPageFinished: (_) async {
            final title = await _webViewController?.getTitle();
            if (mounted) {
              setState(() {
                _isPageLoading = false;
                if (title != null && title.trim().isNotEmpty) {
                  _currentTitle = title.trim();
                }
              });
            }
          },
        ),
      );

    final platformController = controller.platform;
    if (platformController is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(true);
      platformController.setMediaPlaybackRequiresUserGesture(false);
    }

    _webViewController = controller;
    if (widget.controller.httpHealthy) {
      loadHomeUrl();
    }
  }

  void _onControllerChanged() {
    if (widget.controller.httpHealthy && !_hasLoadedInitialUrl) {
      loadHomeUrl();
    }
  }

  void loadHomeUrl() {
    final wc = _webViewController;
    if (wc == null) return;
    _hasLoadedInitialUrl = true;
    wc.loadRequest(Uri.parse(widget.controller.serverUrl));
  }

  Future<bool> handleBackPressed() async {
    final wc = _webViewController;
    if (wc != null && await wc.canGoBack()) {
      await wc.goBack();
      return true;
    }
    widget.onReturnHome();
    return true;
  }

  Color _statusDotColor() {
    final ctrl = widget.controller;
    if (ctrl.serverStatus == ServerStatus.running && ctrl.httpHealthy) {
      return AppTheme.successGreen;
    }
    if (ctrl.serverStatus == ServerStatus.starting ||
        ctrl.serverStatus == ServerStatus.running) {
      return AppTheme.warningAmber;
    }
    if (ctrl.serverStatus == ServerStatus.error) {
      return AppTheme.dangerRed;
    }
    return Colors.white38;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final canShowWeb = _webViewController != null &&
            (ctrl.httpHealthy || _hasLoadedInitialUrl) &&
            ctrl.serverStatus != ServerStatus.stopped;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              handleBackPressed();
            }
          },
          child: Scaffold(
            body: SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      if (!_fullscreen)
                        Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF101626),
                            border: Border(
                              bottom: BorderSide(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              TextButton.icon(
                                onPressed: widget.onReturnHome,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                ),
                                icon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _statusDotColor(),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(Icons.home_rounded, size: 19),
                                  ],
                                ),
                                label: const Text('主页'),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _currentTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '后退',
                                iconSize: 19,
                                visualDensity: VisualDensity.compact,
                                onPressed: () async {
                                  if (await _webViewController?.canGoBack() ??
                                      false) {
                                    await _webViewController?.goBack();
                                  }
                                },
                                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                              ),
                              IconButton(
                                tooltip: '刷新页面',
                                iconSize: 20,
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  if (_hasLoadedInitialUrl) {
                                    _webViewController?.reload();
                                  } else {
                                    loadHomeUrl();
                                  }
                                },
                                icon: const Icon(Icons.refresh_rounded),
                              ),
                              IconButton(
                                tooltip: '全屏模式',
                                iconSize: 20,
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    setState(() => _fullscreen = true),
                                icon: const Icon(Icons.fullscreen_rounded),
                              ),
                            ],
                          ),
                        ),
                      if (_isPageLoading && canShowWeb)
                        LinearProgressIndicator(
                          value: _loadProgress / 100.0,
                          minHeight: 2,
                        ),
                      Expanded(
                        child: canShowWeb
                            ? WebViewWidget(controller: _webViewController!)
                            : _OfflinePlaceholder(
                                controller: ctrl,
                                onReturnHome: widget.onReturnHome,
                                onOpenTerminal: widget.onOpenTerminal,
                                onRetryLoad: loadHomeUrl,
                              ),
                      ),
                    ],
                  ),
                  if (_fullscreen)
                    Positioned(
                      right: 14,
                      bottom: 18,
                      child: Material(
                        color: const Color(0xE6131A2A),
                        borderRadius: BorderRadius.circular(24),
                        elevation: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton.icon(
                                onPressed: widget.onReturnHome,
                                icon: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: _statusDotColor(),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                label: const Text('主页'),
                              ),
                              IconButton(
                                tooltip: '退出全屏',
                                iconSize: 19,
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    setState(() => _fullscreen = false),
                                icon: const Icon(Icons.fullscreen_exit_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OfflinePlaceholder extends StatelessWidget {
  final InstanceController controller;
  final VoidCallback onReturnHome;
  final VoidCallback onOpenTerminal;
  final VoidCallback onRetryLoad;

  const _OfflinePlaceholder({
    required this.controller,
    required this.onReturnHome,
    required this.onOpenTerminal,
    required this.onRetryLoad,
  });

  @override
  Widget build(BuildContext context) {
    final isStarting = controller.serverStatus == ServerStatus.starting ||
        (controller.serverStatus == ServerStatus.running &&
            !controller.httpHealthy);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isStarting)
              const SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            else
              Icon(
                Icons.cloud_off_rounded,
                size: 52,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            const SizedBox(height: 16),
            Text(
              isStarting
                  ? 'Veloce Lab 正在 PRoot 内启动...'
                  : 'Veloce Lab 服务未运行',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isStarting
                  ? '正在等待 ${controller.serverUrl} 端口就绪，就绪后会自动加载工作台。'
                  : '请先启动本地 PRoot 实例，然后即可在应用内使用完整 Web 工作台。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (!isStarting && controller.snapshot.isFullyInstalled)
                  FilledButton.icon(
                    onPressed: () => controller.startServer(),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('启动服务'),
                  ),
                if (isStarting)
                  OutlinedButton.icon(
                    onPressed: onRetryLoad,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('手动刷新'),
                  ),
                OutlinedButton.icon(
                  onPressed: onOpenTerminal,
                  icon: const Icon(Icons.terminal_rounded),
                  label: const Text('查看日志'),
                ),
                TextButton.icon(
                  onPressed: onReturnHome,
                  icon: const Icon(Icons.home_rounded),
                  label: const Text('返回主页'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

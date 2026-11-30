import 'package:flutter/material.dart';

import '../models/instance_state.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class SetupScreen extends StatefulWidget {
  final InstanceController controller;
  final VoidCallback onFinished;

  const SetupScreen({
    super.key,
    required this.controller,
    required this.onFinished,
  });

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late final TextEditingController _repoCtrl;
  late final TextEditingController _branchCtrl;
  late final TextEditingController _portCtrl;
  final ScrollController _logScroll = ScrollController();

  bool _useChinaMirror = true;
  String _runMode = 'dev';
  bool _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.config;
    _repoCtrl = TextEditingController(text: cfg.repoUrl);
    _branchCtrl = TextEditingController(text: cfg.branch);
    _portCtrl = TextEditingController(text: cfg.port.toString());
    _useChinaMirror = cfg.useChinaMirror;
    _runMode = cfg.runMode;
  }

  @override
  void dispose() {
    _repoCtrl.dispose();
    _branchCtrl.dispose();
    _portCtrl.dispose();
    _logScroll.dispose();
    super.dispose();
  }

  Future<void> _showConnectRemoteDialog() async {
    final urlCtrl =
        TextEditingController(text: widget.controller.config.remoteUrl);
    final tokenCtrl =
        TextEditingController(text: widget.controller.config.remoteApiToken);
    String? testResult;
    bool testing = false;

    final connected = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('连接远程 Veloce Lab 实例'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: '远程服务器地址',
                  hintText: 'https://your-veloce.example.com 或 http://192.168.1.10:3000',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tokenCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API Token / Bearer（可选）',
                  hintText: '若使用账号密码登录可留空',
                ),
              ),
              if (testResult != null) ...[
                const SizedBox(height: 8),
                Text(
                  testResult!,
                  style: const TextStyle(fontSize: 12, color: Colors.lightBlueAccent),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDialogState(() {
                        testing = true;
                        testResult = '正在测试连接...';
                      });
                      final (_, msg) = await widget.controller
                          .testRemoteConnection(urlCtrl.text);
                      if (ctx.mounted) {
                        setDialogState(() {
                          testing = false;
                          testResult = msg;
                        });
                      }
                    },
              child: const Text('测试连接'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                final url = urlCtrl.text.trim();
                if (url.isEmpty) return;
                await widget.controller.updateConfig(
                  widget.controller.config.copyWith(
                    connectionMode: 'remote',
                    remoteUrl: url,
                    remoteApiToken: tokenCtrl.text.trim(),
                  ),
                );
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              },
              child: const Text('连接并进入'),
            ),
          ],
        ),
      ),
    );
    urlCtrl.dispose();
    tokenCtrl.dispose();
    if (connected == true && mounted) {
      widget.onFinished();
    }
  }

  Future<void> _startBootstrap() async {
    final port = int.tryParse(_portCtrl.text.trim()) ?? 3000;
    await widget.controller.updateConfig(
      widget.controller.config.copyWith(
        useChinaMirror: _useChinaMirror,
        repoUrl: _repoCtrl.text.trim().isEmpty
            ? 'https://github.com/veloce-ailab/veloce-lab.git'
            : _repoCtrl.text.trim(),
        branch:
            _branchCtrl.text.trim().isEmpty ? 'main' : _branchCtrl.text.trim(),
        port: port.clamp(1024, 65535),
        runMode: _runMode,
      ),
    );

    final ok = await widget.controller.bootstrapEnvironment();
    if (ok && mounted) {
      await widget.controller.startServer(autoNavigate: true);
      widget.onFinished();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isRunning = ctrl.isBootstrapping;
        final snapshot = ctrl.snapshot;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_logScroll.hasClients) {
            _logScroll.jumpTo(_logScroll.position.maxScrollExtent);
          }
        });

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.primarySeed, AppTheme.accentViolet],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.terminal_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Veloce Lab Go',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Android PRoot 完整 Linux 工作环境',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                if (!ctrl.isSupportedPlatform ||
                    !snapshot.anyContainerBinaryReady)
                  Card(
                    color: AppTheme.warningAmber.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppTheme.warningAmber,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              !ctrl.isSupportedPlatform
                                  ? '当前为非 Android 平台，仅可预览界面。请在 Android 设备上安装 APK 以启用本地 Linux 容器环境。'
                                  : '未检测到容器原生库 (libtawcroot.so / libproot.so)。构建 APK 前请先运行 scripts/fetch_proot_libs.sh 拉取二进制。',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '首次启动初始化流程',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _StepRow(
                          title: '1. 下载并解压 Ubuntu 26.04 Base Rootfs',
                          subtitle: '架构: ${snapshot.arch} (glibc 完整 Linux 环境)',
                          done: snapshot.rootfsInstalled,
                          active: ctrl.envStage ==
                                  EnvironmentStage.downloadingRootfs ||
                              ctrl.envStage ==
                                  EnvironmentStage.extractingRootfs,
                        ),
                        _StepRow(
                          title: '2. 安装 Node.js 24 LTS、Git 与构建工具',
                          subtitle: '内置 node:sqlite、Corepack 与 Yarn 4.14.1',
                          done: snapshot.nodeInstalled,
                          active:
                              ctrl.envStage == EnvironmentStage.installingNode,
                        ),
                        _StepRow(
                          title: '3. 拉取 veloce-ailab/veloce-lab 并安装依赖',
                          subtitle: '初始化 yumeri.json 并执行 yarn install',
                          done: snapshot.veloceInstalled,
                          active:
                              ctrl.envStage == EnvironmentStage.installingDeps,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('使用国内镜像源加速'),
                          subtitle: const Text('TUNA Ubuntu 镜像 + npmmirror'),
                          value: _useChinaMirror,
                          onChanged: isRunning
                              ? null
                              : (v) => setState(() => _useChinaMirror = v),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _portCtrl,
                                enabled: !isRunning,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: '本地监听端口',
                                  hintText: '3000',
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _runMode,
                                decoration: const InputDecoration(
                                  labelText: '运行模式',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'dev',
                                    child: Text('Dev (免构建，推荐)'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'prod',
                                    child: Text('Prod (按依赖顺序构建)'),
                                  ),
                                ],
                                onChanged: isRunning
                                    ? null
                                    : (v) {
                                        if (v != null) {
                                          setState(() => _runMode = v);
                                        }
                                      },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _showAdvanced = !_showAdvanced),
                          icon: Icon(_showAdvanced
                              ? Icons.expand_less
                              : Icons.expand_more),
                          label: const Text('高级仓库选项'),
                        ),
                        if (_showAdvanced) ...[
                          const SizedBox(height: 8),
                          TextField(
                            controller: _repoCtrl,
                            enabled: !isRunning,
                            decoration: const InputDecoration(
                              labelText: 'Veloce Lab Git 仓库地址',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _branchCtrl,
                            enabled: !isRunning,
                            decoration: const InputDecoration(
                              labelText: '分支 (Branch)',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                if (isRunning ||
                    ctrl.envStage == EnvironmentStage.error ||
                    ctrl.logs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ctrl.setupMessage,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text('${ctrl.setupProgress}%'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: isRunning
                                ? (ctrl.setupProgress / 100.0).clamp(0.02, 1.0)
                                : (ctrl.envStage == EnvironmentStage.ready
                                    ? 1.0
                                    : 0.0),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            height: 200,
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ListView.builder(
                              controller: _logScroll,
                              itemCount: ctrl.logs.length,
                              itemBuilder: (context, idx) {
                                final entry = ctrl.logs[idx];
                                final color = entry.stream == 'stderr'
                                    ? Colors.redAccent
                                    : entry.stream == 'system'
                                        ? Colors.lightBlueAccent
                                        : Colors.white70;
                                return Text(
                                  entry.line,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: color,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: isRunning ? null : _startBootstrap,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: isRunning
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.rocket_launch_rounded),
                  label: Text(
                    isRunning ? '正在安装 PRoot 环境与依赖...' : '开始安装并启动 Veloce Lab',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                const SizedBox(height: 10),
                if (!isRunning) ...[
                  OutlinedButton.icon(
                    onPressed: _showConnectRemoteDialog,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.cloud_outlined),
                    label: const Text('直接连接远程 Veloce Lab 实例（免装 PRoot）'),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: widget.onFinished,
                    child: const Text('跳过初始化，先进入主页查看'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StepRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool done;
  final bool active;

  const _StepRow({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    Widget icon;
    if (done) {
      icon = const Icon(Icons.check_circle_rounded,
          color: AppTheme.successGreen, size: 22);
    } else if (active) {
      icon = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2.2),
      );
    } else {
      icon = Icon(Icons.radio_button_unchecked,
          color: Colors.white.withValues(alpha: 0.35), size: 22);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

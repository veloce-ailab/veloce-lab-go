import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  final InstanceController controller;
  final VoidCallback onEnvironmentReset;
  final VoidCallback onOpenTerminal;

  const SettingsScreen({
    super.key,
    required this.controller,
    required this.onEnvironmentReset,
    required this.onOpenTerminal,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _portCtrl;
  late final TextEditingController _repoCtrl;
  late final TextEditingController _branchCtrl;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.config;
    _portCtrl = TextEditingController(text: cfg.port.toString());
    _repoCtrl = TextEditingController(text: cfg.repoUrl);
    _branchCtrl = TextEditingController(text: cfg.branch);
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _repoCtrl.dispose();
    _branchCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveBasicSettings() async {
    final port = int.tryParse(_portCtrl.text.trim()) ?? 3000;
    await widget.controller.updateConfig(
      widget.controller.config.copyWith(
        port: port.clamp(1024, 65535),
        repoUrl: _repoCtrl.text.trim().isEmpty
            ? 'https://github.com/veloce-ailab/veloce-lab.git'
            : _repoCtrl.text.trim(),
        branch:
            _branchCtrl.text.trim().isEmpty ? 'main' : _branchCtrl.text.trim(),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('设置已保存，重启 Veloce Lab 后生效')),
      );
    }
  }

  Future<void> _openYumeriEditor() async {
    final initial = await widget.controller.readYumeriConfig();
    if (!mounted) return;
    final editorCtrl = TextEditingController(
      text: initial.isEmpty ? '{\n  "core": {\n    "port": 3000\n  }\n}' : initial,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '编辑 yumeri.json',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        try {
                          final decoded = jsonDecode(editorCtrl.text);
                          editorCtrl.text = const JsonEncoder.withIndent('  ')
                              .convert(decoded);
                        } catch (e) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('JSON 语法错误: $e')),
                          );
                        }
                      },
                      child: const Text('格式化'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        try {
                          jsonDecode(editorCtrl.text);
                        } catch (e) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('JSON 格式不正确: $e')),
                          );
                          return;
                        }
                        await widget.controller
                            .writeYumeriConfig(editorCtrl.text);
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('yumeri.json 已保存，重启实例生效'),
                            ),
                          );
                        }
                      },
                      child: const Text('保存'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: TextField(
                    controller: editorCtrl,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                    ),
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.all(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    editorCtrl.dispose();
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重置 PRoot 环境？'),
        content: const Text(
          '此操作将停止 Veloce Lab 并删除整个 Ubuntu rootfs、Node.js 及 /opt/veloce-lab 数据（包括 SQLite 数据库）。确认继续？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除并重置'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.resetEnvironment();
      widget.onEnvironmentReset();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cfg = widget.controller.config;
        final snap = widget.controller.snapshot;

        return Scaffold(
          appBar: AppBar(title: const Text('实例与环境设置')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        snap.ignoringBatteryOptimizations
                            ? Icons.battery_saver_rounded
                            : Icons.battery_alert_rounded,
                        color: snap.ignoringBatteryOptimizations
                            ? AppTheme.successGreen
                            : AppTheme.warningAmber,
                      ),
                      title: const Text('后台保活 · 忽略电池优化'),
                      subtitle: Text(
                        snap.ignoringBatteryOptimizations
                            ? '已加入电池优化白名单，切后台/锁屏后不易被系统杀死'
                            : '未开启（建议点击开启，防止后台运行 PRoot 时被系统休眠回收）',
                      ),
                      trailing: snap.ignoringBatteryOptimizations
                          ? const Icon(Icons.check_circle_rounded,
                              color: AppTheme.successGreen)
                          : TextButton(
                              onPressed: widget
                                  .controller.requestIgnoreBatteryOptimizations,
                              child: const Text('去开启'),
                            ),
                      onTap: widget.controller.requestIgnoreBatteryOptimizations,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        snap.notificationsEnabled
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_off_rounded,
                        color: snap.notificationsEnabled
                            ? AppTheme.successGreen
                            : AppTheme.warningAmber,
                      ),
                      title: const Text('常驻运行通知'),
                      subtitle: Text(
                        snap.notificationsEnabled
                            ? '通知权限已开启，服务运行/初始化/构建期间将常驻前台通知保活'
                            : '通知权限被关闭，建议开启以显示运行状态并增强保活',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: widget.controller.openNotificationSettings,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('启动应用时自动启动服务端'),
                      subtitle: const Text('每次打开 Veloce Lab Go 自动拉起 PRoot 后端'),
                      value: cfg.autoStart,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(autoStart: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('服务就绪后自动进入工作台'),
                      subtitle: const Text('端口健康检查通过后自动切换到 WebView'),
                      value: cfg.autoOpenWorkspace,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(autoOpenWorkspace: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('挂载手机存储 (/sdcard)'),
                      subtitle: const Text('允许 PRoot 环境内访问 /sdcard（重启生效）'),
                      value: cfg.bindSdcard,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(bindSdcard: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('使用国内镜像源'),
                      subtitle: const Text('TUNA Ubuntu + npmmirror'),
                      value: cfg.useChinaMirror,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(useChinaMirror: v)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '服务端参数',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _portCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: '监听端口',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: cfg.runMode,
                              decoration: const InputDecoration(
                                labelText: '运行模式',
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'dev',
                                    child: Text('Dev (yarn dev，推荐)')),
                                DropdownMenuItem(
                                    value: 'prod',
                                    child: Text('Prod (yarn start)')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  widget.controller
                                      .updateConfig(cfg.copyWith(runMode: v));
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _repoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Git 仓库地址',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _branchCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Git 分支',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _saveBasicSettings,
                          icon: const Icon(Icons.save_rounded, size: 18),
                          label: const Text('保存参数'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: widget.controller.isBuilding
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            )
                          : const Icon(Icons.build_rounded),
                      title: Text(widget.controller.isBuilding
                          ? '正在按依赖顺序构建...'
                          : '手动构建 Veloce Lab'),
                      subtitle: const Text(
                        '执行 yarn workspaces foreach -At run build（按拓扑依赖顺序构建）',
                      ),
                      trailing: widget.controller.isBuilding
                          ? TextButton(
                              onPressed: widget.onOpenTerminal,
                              child: const Text('看日志'),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: widget.controller.isBuilding || !snap.veloceInstalled
                          ? null
                          : () async {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('已开始按依赖顺序构建，可在终端查看实时输出'),
                                  action: SnackBarAction(
                                    label: '看日志',
                                    onPressed: widget.onOpenTerminal,
                                  ),
                                ),
                              );
                              final ok = await widget.controller.buildVeloceLab();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(ok
                                        ? '构建成功！现在可以重启服务以生产模式运行'
                                        : '构建失败，请前往终端查看错误日志'),
                                  ),
                                );
                              }
                            },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.code_rounded),
                      title: const Text('编辑 yumeri.json'),
                      subtitle: const Text('配置插件、端口、认证与存储路径'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _openYumeriEditor,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text('PRoot 路径信息'),
                      subtitle: Text(
                        'Rootfs: ${snap.rootfsDir.isEmpty ? "N/A" : snap.rootfsDir}\n'
                        'NativeLib: ${snap.nativeLibDir.isEmpty ? "N/A" : snap.nativeLibDir}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Card(
                color: AppTheme.dangerRed.withValues(alpha: 0.08),
                child: ListTile(
                  leading: const Icon(Icons.delete_forever_rounded,
                      color: AppTheme.dangerRed),
                  title: const Text(
                    '重置 PRoot 环境',
                    style: TextStyle(
                        color: AppTheme.dangerRed, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('彻底清空 Ubuntu rootfs 与 Veloce Lab，重新执行首次安装'),
                  onTap: _confirmReset,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

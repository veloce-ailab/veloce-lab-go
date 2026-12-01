import 'package:flutter/material.dart';

import '../models/settings_models.dart';
import '../services/instance_controller.dart';
import '../services/settings_controller.dart';
import '../services/veloce_api_modules_ext.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Checks whether installed plugins have newer versions published via the
/// Web backend's `update-checker` API (`POST /api/user/update-checker/check`).
class SettingsPluginUpdatesPage extends StatefulWidget {
  final SettingsController settingsController;
  final InstanceController instanceController;

  const SettingsPluginUpdatesPage({
    super.key,
    required this.settingsController,
    required this.instanceController,
  });

  @override
  State<SettingsPluginUpdatesPage> createState() =>
      _SettingsPluginUpdatesPageState();
}

class _SettingsPluginUpdatesPageState extends State<SettingsPluginUpdatesPage> {
  List<PluginUpdateInfo> _results = const [];
  bool _loading = false;
  String? _error;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check();
    });
  }

  Future<void> _check() async {
    if (_loading) return;
    if (!widget.instanceController.httpHealthy) {
      setState(() {
        _checked = true;
        _results = const [];
        _error = '服务端未运行，无法通过 Web 后端检查插件更新。';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.settingsController.plugins.isEmpty) {
        await widget.settingsController.refreshPlugins();
      }
      final names = widget.settingsController.plugins
          .map((p) => p.name)
          .where((n) => n.isNotEmpty)
          .toSet()
          .toList();
      if (names.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _checked = true;
          _results = const [];
          _error = '未能从服务端获取到已安装插件列表，请确认已登录管理员账号。';
        });
        return;
      }
      final results = await widget.settingsController.chatController.api
          .checkPluginUpdatesViaBackend(names);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _checked = true;
        _results = results;
        _error = results.isEmpty ? '服务端未返回插件更新信息。' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _checked = true;
        _results = const [];
        _error = '检查更新失败: $e';
      });
    }
  }

  Future<void> _updateAll() async {
    final updatable = _results.where((r) => r.hasUpdate).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('更新全部插件？'),
        content: Text(
          '将重装 $updatable 个有更新的插件到最新发布版本，并保留 data 目录。'
          '服务端会先停止，完成后需要重新启动。\n\n'
          '更新方式是重装整个部署：插件之间共享依赖，逐个升级会让 node_modules '
          '处于半新半旧的状态。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('更新'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (widget.instanceController.isRemoteMode) {
      final targets = _results.where((r) => r.hasUpdate).toList();
      var failed = 0;
      for (final item in targets) {
        final err = await widget.settingsController.installPlugin(
          name: item.name,
          version: item.availableVersion.isNotEmpty
              ? item.availableVersion
              : 'latest',
        );
        if (err != null) failed++;
      }
      if (!mounted) return;
      showSettingsSnack(
        context,
        failed == 0
            ? '已通过服务端更新 ${targets.length} 个插件'
            : '更新完成，其中 $failed 个插件失败',
      );
      await _check();
      return;
    }

    await widget.instanceController.stopServer();
    final ok = await widget.instanceController.reinstallVeloceLab(
      keepData: true,
      upgrade: true,
    );
    if (!mounted) return;
    showSettingsSnack(
      context,
      ok ? '插件已更新到最新版本，正在重启服务端' : '更新失败，请前往终端查看日志',
    );
    if (ok) {
      await widget.instanceController.startServer();
      if (mounted) await _check();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.instanceController,
        widget.settingsController,
      ]),
      builder: (context, _) {
        final updating = widget.instanceController.isReinstalling;
        final withUpdates = _results.where((r) => r.hasUpdate).toList();
        final unreachable = _results
            .where((r) => !r.registryAvailable || !r.packageFound)
            .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('插件更新'),
            actions: [
              IconButton(
                tooltip: '重新检查',
                onPressed: _loading || updating ? null : _check,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _check,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_error != null) SettingsErrorCard(message: _error!),
                if (_loading && _results.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_checked && _results.isNotEmpty) ...[
                  _SummaryCard(
                    total: _results.length,
                    withUpdates: withUpdates.length,
                    unreachable: unreachable.length,
                    onUpdateAll:
                        updating || withUpdates.isEmpty ? null : _updateAll,
                    updating: updating,
                  ),
                  const SettingsSectionHeader(title: '可更新'),
                  if (withUpdates.isEmpty)
                    const SettingsStateView(
                      icon: Icons.verified_rounded,
                      title: '全部插件都是最新版本',
                      detail: '所有已安装插件与 npm 上的发布版本一致。',
                    )
                  else
                    for (final item in withUpdates) _UpdateTile(item: item),
                  if (unreachable.isNotEmpty) ...[
                    const SettingsSectionHeader(title: '无法确认'),
                    for (final item in unreachable)
                      _UpdateTile(item: item, muted: true),
                  ],
                  const SettingsSectionHeader(title: '全部插件'),
                  for (final item in _results
                      .where((r) => !r.hasUpdate && !unreachable.contains(r)))
                    _UpdateTile(item: item, muted: true),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int total;
  final int withUpdates;
  final int unreachable;
  final Future<void> Function()? onUpdateAll;
  final bool updating;

  const _SummaryCard({
    required this.total,
    required this.withUpdates,
    required this.unreachable,
    required this.onUpdateAll,
    required this.updating,
  });

  @override
  Widget build(BuildContext context) {
    final clean = withUpdates == 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  clean
                      ? Icons.check_circle_rounded
                      : Icons.system_update_alt_rounded,
                  color: clean ? AppTheme.successGreen : AppTheme.warningAmber,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    clean
                        ? '全部插件都是最新版本'
                        : '$withUpdates 个插件有新版本',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '已检查 $total 个插件'
              '${unreachable > 0 ? "，其中 $unreachable 个无法从 npm 确认" : ""}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
            if (!clean) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: updating ? null : onUpdateAll,
                  icon: updating
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: Text(updating ? '正在更新...' : '更新全部'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '更新会重装整个部署以保持依赖一致，data 目录不受影响。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UpdateTile extends StatelessWidget {
  final PluginUpdateInfo item;
  final bool muted;

  const _UpdateTile({required this.item, this.muted = false});

  String get _detail {
    if (!item.registryAvailable) return '无法连接 npm registry';
    if (!item.packageFound) return '该版本尚未发布到 npm';
    return '${item.currentVersion} → ${item.availableVersion}';
  }

  Color get _color {
    if (!item.registryAvailable || !item.packageFound) return Colors.white38;
    return item.hasUpdate ? AppTheme.warningAmber : AppTheme.successGreen;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        leading: Icon(
          !item.registryAvailable || !item.packageFound
              ? Icons.help_outline_rounded
              : (item.hasUpdate
                  ? Icons.arrow_circle_up_rounded
                  : Icons.check_circle_outline_rounded),
          color: _color,
          size: 20,
        ),
        title: Text(
          item.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: muted ? FontWeight.normal : FontWeight.w600,
          ),
        ),
        subtitle: Text(
          _detail,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: Colors.white.withValues(alpha: muted ? 0.45 : 0.65),
          ),
        ),
        trailing: item.hasUpdate
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.warningAmber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '可更新',
                  style:
                      TextStyle(fontSize: 10.5, color: AppTheme.warningAmber),
                ),
              )
            : null,
      ),
    );
  }
}
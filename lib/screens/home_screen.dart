import 'package:flutter/material.dart';

import '../models/instance_state.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class HomeScreen extends StatelessWidget {
  final InstanceController controller;
  final VoidCallback onOpenWorkspace;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenSetup;

  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenWorkspace,
    required this.onOpenTerminal,
    required this.onOpenSettings,
    required this.onOpenSetup,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final status = controller.serverStatus;
        final isRunning = status == ServerStatus.running;
        final isStarting = status == ServerStatus.starting;
        final isStopping = status == ServerStatus.stopping;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.primarySeed, AppTheme.accentViolet],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Veloce Lab Go',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '刷新状态',
                onPressed: controller.refreshStatus,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: controller.refreshStatus,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                // 1. Instance Status Hero Card
                _InstanceStatusCard(
                  controller: controller,
                  onOpenWorkspace: onOpenWorkspace,
                  onOpenSetup: onOpenSetup,
                ),
                const SizedBox(height: 14),

                if (controller.isSupportedPlatform &&
                    (!snapshot.ignoringBatteryOptimizations ||
                        !snapshot.notificationsEnabled)) ...[
                  Card(
                    color: AppTheme.warningAmber.withValues(alpha: 0.10),
                    child: ListTile(
                      leading: const Icon(
                        Icons.shield_outlined,
                        color: AppTheme.warningAmber,
                      ),
                      title: const Text(
                        '增强后台保活',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        !snapshot.notificationsEnabled
                            ? '请开启通知权限，以便常驻前台运行通知保活'
                            : '建议忽略电池优化，防止锁屏或切换应用后 PRoot 服务端被系统回收',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: TextButton(
                        onPressed: !snapshot.notificationsEnabled
                            ? controller.openNotificationSettings
                            : controller.requestIgnoreBatteryOptimizations,
                        child: const Text('去开启'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 2. PRoot Environment Metrics Grid
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.memory_rounded,
                        label: '容器引擎',
                        value: snapshot.rootfsInstalled
                            ? ((!controller.config.useProotCompat &&
                                    snapshot.tawcrootBinaryReady)
                                ? 'tawcroot'
                                : 'PRoot 兼容')
                            : '未初始化',
                        sub: 'Ubuntu 26.04 · ${snapshot.arch}',
                        accent: snapshot.rootfsInstalled
                            ? AppTheme.successGreen
                            : AppTheme.warningAmber,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.storage_rounded,
                        label: '环境占用',
                        value: formatBytes(snapshot.diskUsageBytes),
                        sub: snapshot.nodeInstalled
                            ? 'Node.js 24 LTS'
                            : 'Node 未安装',
                        accent: AppTheme.primarySeed,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.lan_rounded,
                        label: '本地端点',
                        value: ':${controller.config.port}',
                        sub: controller.httpHealthy ? 'HTTP 健康' : '等待响应',
                        accent: controller.httpHealthy
                            ? AppTheme.successGreen
                            : Colors.white54,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.timer_outlined,
                        label: '运行时长',
                        value: isRunning || isStarting
                            ? formatDuration(controller.uptime)
                            : '--',
                        sub: isRunning && snapshot.serverPid > 0
                            ? 'PID ${snapshot.serverPid}'
                            : '模式: ${controller.config.runMode}',
                        accent: AppTheme.accentViolet,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. Quick Actions
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '快捷操作',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            ActionChip(
                              avatar: const Icon(Icons.terminal_rounded,
                                  size: 18),
                              label: const Text('PRoot 终端'),
                              onPressed: onOpenTerminal,
                            ),
                            ActionChip(
                              avatar: controller.isUpdating
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.system_update_alt_rounded,
                                      size: 18),
                              label: Text(controller.isUpdating
                                  ? '正在更新...'
                                  : '更新 Veloce Lab'),
                              onPressed: controller.isUpdating ||
                                      !snapshot.veloceInstalled
                                  ? null
                                  : () async {
                                      final ok =
                                          await controller.updateVeloceLab();
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(ok
                                                ? 'Veloce Lab 更新完成，重启服务后生效'
                                                : '更新失败，请查看终端日志'),
                                          ),
                                        );
                                      }
                                    },
                            ),
                            ActionChip(
                              avatar:
                                  const Icon(Icons.tune_rounded, size: 18),
                              label: const Text('编辑 yumeri.json'),
                              onPressed: onOpenSettings,
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.restart_alt_rounded,
                                  size: 18),
                              label: const Text('重启实例'),
                              onPressed: isStopping || !snapshot.isFullyInstalled
                                  ? null
                                  : () => controller.restartServer(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Recent Logs Preview Card
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: onOpenTerminal,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.receipt_long_rounded, size: 18),
                              const SizedBox(width: 8),
                              const Text(
                                '实时运行日志',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '查看全部 →',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: controller.logs.isEmpty
                                ? const Text(
                                    '暂无日志输出。启动服务后将在此实时显示 PRoot 与 Veloce Lab 日志。',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color: Colors.white54,
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: controller.logs
                                        .skip(controller.logs.length > 6
                                            ? controller.logs.length - 6
                                            : 0)
                                        .map((entry) {
                                      final color = entry.stream == 'stderr'
                                          ? Colors.redAccent
                                          : entry.stream == 'system'
                                              ? Colors.lightBlueAccent
                                              : Colors.white70;
                                      return Text(
                                        entry.line,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.5,
                                          color: color,
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InstanceStatusCard extends StatelessWidget {
  final InstanceController controller;
  final VoidCallback onOpenWorkspace;
  final VoidCallback onOpenSetup;

  const _InstanceStatusCard({
    required this.controller,
    required this.onOpenWorkspace,
    required this.onOpenSetup,
  });

  @override
  Widget build(BuildContext context) {
    final snapshot = controller.snapshot;
    final status = controller.serverStatus;

    Color badgeColor;
    String statusText;
    String statusDetail;

    if (!snapshot.isFullyInstalled) {
      badgeColor = AppTheme.warningAmber;
      statusText = '未初始化';
      statusDetail = '需要首次安装 PRoot Ubuntu 与 Veloce Lab 依赖';
    } else {
      switch (status) {
        case ServerStatus.running:
          badgeColor = controller.httpHealthy
              ? AppTheme.successGreen
              : AppTheme.warningAmber;
          statusText = controller.httpHealthy ? '运行中 · 健康' : '运行中 · 启动中';
          statusDetail =
              'PRoot 实例正在 ${controller.serverUrl} 提供服务';
          break;
        case ServerStatus.starting:
          badgeColor = AppTheme.warningAmber;
          statusText = '正在启动';
          statusDetail = '正在 PRoot 容器内拉起 Yumeri / Veloce Lab...';
          break;
        case ServerStatus.stopping:
          badgeColor = Colors.orangeAccent;
          statusText = '正在停止';
          statusDetail = '正在安全关闭 PRoot 进程树...';
          break;
        case ServerStatus.error:
          badgeColor = AppTheme.dangerRed;
          statusText = '运行异常';
          statusDetail = controller.lastError ?? '服务异常退出，请查看日志';
          break;
        case ServerStatus.stopped:
          badgeColor = Colors.white54;
          statusText = '已停止';
          statusDetail = '点击下方按钮启动本地 Veloce Lab 实例';
          break;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: badgeColor.withValues(alpha: 0.6),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  statusText,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    controller.config.runMode.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              statusDetail,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 16),
            if (!snapshot.isFullyInstalled)
              FilledButton.icon(
                onPressed: onOpenSetup,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.download_rounded),
                label: const Text('前往首次安装向导'),
              )
            else
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: status == ServerStatus.running
                          ? onOpenWorkspace
                          : (status == ServerStatus.stopped ||
                                  status == ServerStatus.error)
                              ? () => controller.startServer(autoNavigate: true)
                              : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: Icon(
                        status == ServerStatus.running
                            ? Icons.open_in_browser_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        status == ServerStatus.running
                            ? '进入工作台'
                            : status == ServerStatus.starting
                                ? '启动中...'
                                : '启动 Veloce Lab',
                      ),
                    ),
                  ),
                  if (status == ServerStatus.running ||
                      status == ServerStatus.starting) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: controller.stopServer,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          foregroundColor: AppTheme.dangerRed,
                          side: BorderSide(
                            color: AppTheme.dangerRed.withValues(alpha: 0.5),
                          ),
                        ),
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('停止'),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color accent;

  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: accent),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

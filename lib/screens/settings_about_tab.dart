import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/instance_state.dart';
import '../services/instance_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';

/// 与 pubspec.yaml 中的 `version` 保持同步（pubspec 版本即 0.1.0+1）。
const String appVersion = '0.1.0+1';

/// 关于页：应用身份、服务端信息、运行环境、源码与许可证。
class SettingsAboutTab extends StatefulWidget {
  final SettingsController settingsController;
  final InstanceController instanceController;

  const SettingsAboutTab({
    super.key,
    required this.settingsController,
    required this.instanceController,
  });

  @override
  State<SettingsAboutTab> createState() => _SettingsAboutTabState();
}

class _SettingsAboutTabState extends State<SettingsAboutTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.settingsController.refreshServerInfo();
    });
  }

  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool mono = true}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SelectableText(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              fontWeight: mono ? FontWeight.w600 : FontWeight.w400,
              fontFamily: mono ? 'monospace' : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _identityCard() {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.primarySeed,
                    AppTheme.accentViolet.withValues(alpha: 0.9),
                  ],
                ),
              ),
              child: const Icon(Icons.terminal_rounded,
                  color: Colors.white, size: 27),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Veloce Lab Go',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Android PRoot 版 Veloce Lab 客户端',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.primarySeed.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '应用版本 $appVersion',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                          ).copyWith(color: AppTheme.primarySeed),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final settings = widget.settingsController;
    final instance = widget.instanceController;
    final info = settings.serverInfo;
    final snapshot = instance.snapshot;
    final config = instance.config;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _identityCard(),
        _sectionCard(
          title: '服务端信息',
          children: [
            _row('站点名称', info?.siteName ?? 'N/A', mono: false),
            _row('后端版本', info?.backendVersion ?? 'N/A'),
            _row('版本类型', info?.edition ?? 'N/A'),
            _row('当前实例地址', instance.serverUrl),
            _row('连接模式', instance.isRemoteMode ? '远程实例' : '本地 PRoot',
                mono: false),
            _row('监听端口', '${config.port}'),
          ],
        ),
        _sectionCard(
          title: '运行环境',
          children: [
            _row('架构', snapshot.arch),
            _row('容器引擎', snapshot.activeEngine),
            _row('磁盘占用', formatBytes(snapshot.diskUsageBytes)),
            _row(
              'Rootfs 路径',
              snapshot.rootfsDir.isNotEmpty ? snapshot.rootfsDir : 'N/A',
            ),
            _row(
              'NativeLib 路径',
              snapshot.nativeLibDir.isNotEmpty ? snapshot.nativeLibDir : 'N/A',
            ),
          ],
        ),
        _sectionCard(
          title: '源码',
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => launchUrl(
                Uri.parse('https://github.com/veloce-ailab/veloce-lab'),
                mode: LaunchMode.externalApplication,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.code_rounded, size: 17, color: Colors.white70),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Veloce Lab（原版服务端与 Web）',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          SizedBox(height: 2),
                          Text('github.com/veloce-ailab/veloce-lab',
                              style: TextStyle(fontSize: 11.5, color: Colors.white54)),
                        ],
                      ),
                    ),
                    Icon(Icons.open_in_new_rounded,
                        size: 16, color: Colors.white.withValues(alpha: 0.45)),
                  ],
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => launchUrl(
                Uri.parse('https://github.com/veloce-ailab/veloce-lab-go'),
                mode: LaunchMode.externalApplication,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.phone_android_rounded,
                        size: 17, color: Colors.white70),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Veloce Lab Go（Android Flutter 客户端）',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          SizedBox(height: 2),
                          Text('github.com/veloce-ailab/veloce-lab-go',
                              style: TextStyle(fontSize: 11.5, color: Colors.white54)),
                        ],
                      ),
                    ),
                    Icon(Icons.open_in_new_rounded,
                        size: 16, color: Colors.white.withValues(alpha: 0.45)),
                  ],
                ),
              ),
            ),
          ],
        ),
        _sectionCard(
          title: '许可证',
          children: [
            _row('许可证', 'GNU General Public License v3.0', mono: false),
            Text(
              '本项目基于 GPLv3 开源；UI 设计参考 DSH GO。',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            '© ${DateTime.now().year} Veloce Lab Go · PRoot on Android',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.35),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.settingsController,
        widget.instanceController,
      ]),
      builder: (context, _) => _buildBody(),
    );
  }
}

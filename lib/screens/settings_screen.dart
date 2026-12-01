import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'settings_about_tab.dart';
import 'settings_account_tab.dart';
import 'settings_agents_tab.dart';
import 'settings_assistant_prefs_tab.dart';
import 'settings_channels_tab.dart';
import 'settings_extra/settings_admin_and_system_page.dart';
import 'settings_extra/settings_billing_page.dart';
import 'settings_extra/settings_devices_page.dart';
import 'settings_extra/settings_market_page.dart';
import 'settings_extra/settings_message_channels_page.dart';
import 'settings_messages_tab.dart';
import 'settings_plugins_tab.dart';
import 'settings_tools_tab.dart';
import 'settings_usage_tab.dart';
import 'workspace_tools/quota_monitor_screen.dart';

class SettingsScreen extends StatelessWidget {
  final InstanceController controller;
  final ChatController chatController;
  final SettingsController settingsController;
  final VoidCallback onEnvironmentReset;
  final VoidCallback onOpenTerminal;

  const SettingsScreen({
    super.key,
    required this.controller,
    required this.chatController,
    required this.settingsController,
    required this.onEnvironmentReset,
    required this.onOpenTerminal,
  });

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Pushes one of the contributed settings panels inside a plain app bar, the
  /// way the web console renders every contribution inside its settings frame.
  void _pushPanel(
    BuildContext context, {
    required String title,
    required Widget body,
    List<Widget> actions = const [],
  }) {
    _push(
      context,
      Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, chatController, settingsController]),
      builder: (context, _) {
        final cfg = controller.config;
        final snap = controller.snapshot;
        final profile = settingsController.profile;
        final unread = settingsController.unreadMessageCount;
        final online = controller.httpHealthy;

        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const _SectionHeader(title: '账户'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: Icons.account_circle_outlined,
                      iconColor: const Color(0xFF60A5FA),
                      title: '账户资料',
                      subtitle: profile != null
                          ? '${profile.displayName} · ${profile.isAdmin ? "管理员" : "普通用户"}'
                          : (chatController.authRequired
                              ? '当前实例已开启认证，点击登录'
                              : '查看与修改用户名、邮箱与手机号'),
                      onTap: () => _push(
                        context,
                        SettingsAccountTab(
                          settingsController: settingsController,
                          chatController: chatController,
                          instanceController: controller,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.lock_outline_rounded,
                      iconColor: AppTheme.warningAmber,
                      title: '安全',
                      subtitle: '修改账号密码与会话安全',
                      onTap: () => _push(
                        context,
                        SettingsSecurityPage(
                          settingsController: settingsController,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const _SectionHeader(title: '外观与通知'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: Icons.palette_outlined,
                      iconColor: AppTheme.primarySeed,
                      title: '外观与语言',
                      subtitle: '深浅色主题、应用主题色与界面语言',
                      onTap: () => _push(context, const _ThemeColorPage()),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.notifications_none_rounded,
                      iconColor: AppTheme.accentViolet,
                      title: '通知与消息',
                      subtitle: unread > 0
                          ? '有 $unread 条未读消息 · 管理通知类型开关'
                          : '消息中心与通知类型开关',
                      onTap: () => _push(
                        context,
                        SettingsMessagesTab(
                          settingsController: settingsController,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const _SectionHeader(title: '模型与对话'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: Icons.hub_outlined,
                      iconColor: AppTheme.primarySeed,
                      title: '渠道与模型',
                      subtitle:
                          '已配置 ${chatController.catalog.length} 个启用渠道 · 管理 API Key 与模型同步',
                      onTap: () => _push(
                        context,
                        Scaffold(
                          appBar: AppBar(title: const Text('渠道与模型')),
                          body: SettingsChannelsTab(
                            chatController: chatController,
                            instanceController: controller,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.auto_awesome_outlined,
                      iconColor: AppTheme.accentViolet,
                      title: '助理管理',
                      subtitle:
                          '共 ${chatController.agents.length} 个助理 · 创建与编辑系统提示词及默认模型',
                      onTap: () => _push(
                        context,
                        Scaffold(
                          appBar: AppBar(title: const Text('助理管理')),
                          body: SettingsAgentsTab(
                            chatController: chatController,
                            instanceController: controller,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.psychology_alt_outlined,
                      iconColor: const Color(0xFF38BDF8),
                      title: '助手偏好',
                      subtitle: '会话标题生成模型与审批助理',
                      onTap: () => _push(
                        context,
                        SettingsAssistantPreferencePage(
                          chatController: chatController,
                          settingsController: settingsController,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.devices_other_rounded,
                      iconColor: const Color(0xFF34D399),
                      title: '设备与连接器',
                      subtitle: '管理已连接设备、配对 Token、SSH 远程设备与凭证',
                      onTap: () => _push(
                        context,
                        SettingsDevicesPage(chatController: chatController),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.forum_outlined,
                      iconColor: const Color(0xFF60A5FA),
                      title: '外部消息渠道',
                      subtitle: '配置 Telegram / Discord / QQ / 微信等消息接入',
                      onTap: () => _push(
                        context,
                        SettingsMessageChannelsPage(
                            chatController: chatController),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.account_balance_wallet_outlined,
                      iconColor: AppTheme.successGreen,
                      title: '上游配额监控',
                      subtitle: '实时查看各上游渠道余额与可用配额',
                      onTap: () => _push(
                        context,
                        QuotaMonitorScreen(chatController: chatController),
                      ),
                    ),
                  ],
                ),
              ),

              const _SectionHeader(title: '连接与运行环境'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: cfg.isRemoteMode
                          ? Icons.cloud_done_outlined
                          : Icons.phone_android_rounded,
                      iconColor: const Color(0xFF60A5FA),
                      title: '连接模式与远程实例',
                      subtitle: cfg.isRemoteMode
                          ? '当前：远程实例 (${controller.serverUrl})'
                          : '当前：本地 PRoot 实例 (:${cfg.port})',
                      onTap: () => _push(
                        context,
                        _ConnectionSettingsPage(controller: controller),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.dns_outlined,
                      iconColor: AppTheme.successGreen,
                      title: '容器环境与构建',
                      subtitle:
                          '引擎: ${cfg.useProotCompat || !snap.tawcrootBinaryReady ? "PRoot 兼容模式" : "tawcroot"} · 生产模式',
                      onTap: () => _push(
                        context,
                        _ProotEnvSettingsPage(
                          controller: controller,
                          onOpenTerminal: onOpenTerminal,
                          onEnvironmentReset: onEnvironmentReset,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.shield_outlined,
                      iconColor: snap.ignoringBatteryOptimizations &&
                              snap.notificationsEnabled
                          ? AppTheme.successGreen
                          : AppTheme.warningAmber,
                      title: '后台运行保活',
                      subtitle: snap.ignoringBatteryOptimizations
                          ? '电池优化白名单已开启 · 常驻通知保活'
                          : '建议开启电池优化白名单防止后台休眠回收',
                      onTap: () => _push(
                        context,
                        _KeepAliveSettingsPage(controller: controller),
                      ),
                    ),
                  ],
                ),
              ),

              const _SectionHeader(title: '管理与统计'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: Icons.extension_outlined,
                      iconColor: const Color(0xFFA78BFA),
                      title: '插件管理',
                      subtitle: online
                          ? '启用、禁用、重载插件并编辑插件配置'
                          : '需要服务端运行并登录管理员账号',
                      onTap: () => _push(
                        context,
                        SettingsPluginsTab(
                          settingsController: settingsController,
                          instanceController: controller,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.handyman_outlined,
                      iconColor: AppTheme.warningAmber,
                      title: '已注册工具',
                      subtitle: '查看插件按会话动态挂载的聊天工具',
                      onTap: () => _pushPanel(
                        context,
                        title: '已注册工具',
                        body: SettingsToolsTab(
                          settingsController: settingsController,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.insights_outlined,
                      iconColor: AppTheme.successGreen,
                      title: '使用统计',
                      subtitle: '按日期区间查看请求数与 Token 用量',
                      onTap: () => _pushPanel(
                        context,
                        title: '统计信息',
                        body: SettingsUsageTab(
                          settingsController: settingsController,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.storefront_outlined,
                      iconColor: const Color(0xFF38BDF8),
                      title: '插件市场与外部源',
                      subtitle: '浏览安装市场插件、管理外部插件源',
                      onTap: () => _push(
                        context,
                        SettingsMarketPage(chatController: chatController),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.payments_outlined,
                      iconColor: AppTheme.warningAmber,
                      title: '计费与配额（管理员）',
                      subtitle: '配置模型定价与用户消费配额',
                      onTap: () => _push(
                        context,
                        SettingsBillingPage(chatController: chatController),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.manage_accounts_outlined,
                      iconColor: const Color(0xFFF472B6),
                      title: '用户管理（管理员）',
                      subtitle: '查看、创建、编辑与删除实例用户',
                      onTap: () => _push(
                        context,
                        SettingsAdminUsersPage(chatController: chatController),
                      ),
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.tune_rounded,
                      iconColor: const Color(0xFF94A3B8),
                      title: '系统代理与新手引导',
                      subtitle: '配置网络代理、全局开关与初始化检查清单',
                      onTap: () => _push(
                        context,
                        SettingsSystemAndGuidePage(
                            chatController: chatController),
                      ),
                    ),
                  ],
                ),
              ),

              const _SectionHeader(title: '调试与关于'),
              Card(
                child: Column(
                  children: [
                    _CategoryTile(
                      icon: Icons.terminal_rounded,
                      iconColor: Colors.white70,
                      title: 'PRoot 控制台与日志',
                      subtitle: '查看实时运行日志并在 PRoot Ubuntu 内执行命令',
                      onTap: onOpenTerminal,
                    ),
                    const Divider(height: 1),
                    _CategoryTile(
                      icon: Icons.info_outline_rounded,
                      iconColor: const Color(0xFF60A5FA),
                      title: '关于',
                      subtitle: '应用版本、服务端构建信息与运行环境',
                      onTap: () => _pushPanel(
                        context,
                        title: '关于',
                        body: SettingsAboutTab(
                          settingsController: settingsController,
                          instanceController: controller,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThemeColorPage extends StatelessWidget {
  const _ThemeColorPage();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppTheme.primaryNotifier,
        AppTheme.themeModeNotifier,
        AppTheme.localeNotifier,
      ]),
      builder: (context, _) {
        final current = AppTheme.primarySeed;
        final mode = AppTheme.themeMode;
        final locale = AppTheme.localeCode;
        return Scaffold(
          appBar: AppBar(title: const Text('外观与语言')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ThemePreview(color: current),
              const SizedBox(height: 18),
              Text(
                '显示模式',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_outlined, size: 17),
                    label: Text('深色'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_outlined, size: 17),
                    label: Text('浅色'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_outlined, size: 17),
                    label: Text('跟随系统'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) => AppTheme.setThemeMode(s.first),
              ),
              const SizedBox(height: 18),
              Text(
                '界面语言',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'zh', label: Text('简体中文')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {locale},
                onSelectionChanged: (s) => AppTheme.setLocaleCode(s.first),
              ),
              const SizedBox(height: 18),
              Text(
                '预设主题色',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final p in AppTheme.presetColors)
                    TapScale(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => AppTheme.setPrimary(p.$2),
                      child: Container(
                        width: 76,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: current.toARGB32() == p.$2.toARGB32()
                                ? p.$2
                                : Theme.of(context)
                                    .colorScheme
                                    .outline
                                    .withValues(alpha: 0.2),
                            width: 1.6,
                          ),
                        ),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor: p.$2,
                              child: current.toARGB32() == p.$2.toARGB32()
                                  ? const Icon(Icons.check_rounded,
                                      size: 17, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(height: 6),
                            Text(p.$1, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => AppTheme.setPrimary(AppTheme.defaultPrimary),
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('恢复默认（绿色）'),
              ),
              const SizedBox(height: 14),
              Text(
                '外观与主题色会立即应用到整个应用并保存在本机。WebView 工作台的配色由'
                '服务端的「设置 → 主题设置」控制，与此处相互独立。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.55,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      scaleDown: 0.98,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.58),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}

class _ConnectionSettingsPage extends StatefulWidget {
  final InstanceController controller;

  const _ConnectionSettingsPage({required this.controller});

  @override
  State<_ConnectionSettingsPage> createState() =>
      _ConnectionSettingsPageState();
}

class _ConnectionSettingsPageState extends State<_ConnectionSettingsPage> {
  late final TextEditingController _remoteUrlCtrl;
  late final TextEditingController _remoteTokenCtrl;
  bool _testingRemote = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.config;
    _remoteUrlCtrl = TextEditingController(text: cfg.remoteUrl);
    _remoteTokenCtrl = TextEditingController(text: cfg.remoteApiToken);
  }

  @override
  void dispose() {
    _remoteUrlCtrl.dispose();
    _remoteTokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({required String mode}) async {
    final url = _remoteUrlCtrl.text.trim();
    if (mode == 'remote' && url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写远程实例地址')),
      );
      return;
    }
    // Switching to a remote instance is only useful if that instance answers,
    // so the health check runs first and an unreachable address keeps the
    // current mode instead of leaving the app pointing at nothing.
    if (mode == 'remote') {
      setState(() => _testingRemote = true);
      final (ok, msg) = await widget.controller.testRemoteConnection(url);
      if (!mounted) return;
      setState(() => _testingRemote = false);
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法连接远程实例: $msg')),
        );
        return;
      }
    }
    await widget.controller.updateConfig(
      widget.controller.config.copyWith(
        connectionMode: mode,
        remoteUrl: url,
        remoteApiToken: _remoteTokenCtrl.text.trim(),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mode == 'remote'
              ? '已切换到远程实例: ${widget.controller.serverUrl}'
              : '已切换回本地 PRoot 实例'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cfg = widget.controller.config;
        return Scaffold(
          appBar: AppBar(title: const Text('连接模式与远程实例')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'local',
                              icon:
                                  Icon(Icons.phone_android_rounded, size: 17),
                              label: Text('本地 PRoot'),
                            ),
                            ButtonSegment(
                              value: 'remote',
                              icon: Icon(Icons.cloud_outlined, size: 17),
                              label: Text('远程实例'),
                            ),
                          ],
                          selected: {cfg.connectionMode},
                          onSelectionChanged: (set) {
                            final nextMode = set.first;
                            if (nextMode == 'local') {
                              _save(mode: 'local');
                            } else {
                              _save(mode: 'remote');
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _remoteUrlCtrl,
                        decoration: const InputDecoration(
                          labelText: '远程 Veloce Lab 地址',
                          hintText:
                              'https://veloce.example.com 或 http://192.168.1.10:3000',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _remoteTokenCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'API Token / Bearer（可选）',
                          hintText: '使用账号密码登录时可留空',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _testingRemote
                                ? null
                                : () async {
                                    setState(() => _testingRemote = true);
                                    final (_, msg) = await widget.controller
                                        .testRemoteConnection(
                                            _remoteUrlCtrl.text);
                                    if (mounted) {
                                      setState(() => _testingRemote = false);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text(msg)),
                                      );
                                    }
                                  },
                            icon: _testingRemote
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.wifi_tethering_rounded,
                                    size: 17),
                            label: const Text('测试连接'),
                          ),
                          const Spacer(),
                          FilledButton.icon(
                            onPressed: () => _save(mode: 'remote'),
                            icon:
                                const Icon(Icons.cloud_done_outlined, size: 17),
                            label: const Text('连接远程'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _KeepAliveSettingsPage extends StatelessWidget {
  final InstanceController controller;

  const _KeepAliveSettingsPage({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final snap = controller.snapshot;
        return Scaffold(
          appBar: AppBar(title: const Text('后台运行保活')),
          body: ListView(
            padding: const EdgeInsets.all(16),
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
                      title: const Text('忽略电池优化'),
                      subtitle: Text(
                        snap.ignoringBatteryOptimizations
                            ? '已加入白名单，切后台/锁屏后不易被系统杀死'
                            : '未开启（建议点击开启，防止后台运行 PRoot 时被系统休眠回收）',
                      ),
                      trailing: snap.ignoringBatteryOptimizations
                          ? const Icon(Icons.check_circle_rounded,
                              color: AppTheme.successGreen)
                          : TextButton(
                              onPressed:
                                  controller.requestIgnoreBatteryOptimizations,
                              child: const Text('去开启'),
                            ),
                      onTap: controller.requestIgnoreBatteryOptimizations,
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
                      onTap: controller.openNotificationSettings,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProotEnvSettingsPage extends StatefulWidget {
  final InstanceController controller;
  final VoidCallback onOpenTerminal;
  final VoidCallback onEnvironmentReset;

  const _ProotEnvSettingsPage({
    required this.controller,
    required this.onOpenTerminal,
    required this.onEnvironmentReset,
  });

  @override
  State<_ProotEnvSettingsPage> createState() => _ProotEnvSettingsPageState();
}

class _ProotEnvSettingsPageState extends State<_ProotEnvSettingsPage> {
  late final TextEditingController _portCtrl;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.config;
    _portCtrl = TextEditingController(text: cfg.port.toString());
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveBasicSettings() async {
    final port = int.tryParse(_portCtrl.text.trim()) ?? 3000;
    await widget.controller.updateConfig(
      widget.controller.config.copyWith(
        port: port.clamp(1024, 65535),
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
      text: initial.isEmpty
          ? '{\n  "core": {\n    "port": 3000\n  }\n}'
          : initial,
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
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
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

  Future<void> _confirmReinstall({required bool keepData}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(keepData ? '重装 Veloce Lab 本体？' : '重装并清空数据？'),
        content: Text(
          keepData
              ? '将按 yumeri.json 重新安装全部插件并重建 node_modules，'
                  '数据库、上传文件与记忆都会保留。服务端会先停止，完成后需要重新启动。'
              : '将按 yumeri.json 重新安装全部插件，并删除 /opt/veloce-lab/data'
                  '（SQLite 数据库、上传文件、记忆）。此操作不可撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: keepData
                ? null
                : FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(keepData ? '开始重装' : '重装并清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await widget.controller.stopServer();
    final ok = await widget.controller.reinstallVeloceLab(keepData: keepData);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? '重装完成，正在重启服务端...' : '重装失败，请前往终端查看日志'),
        action: SnackBarAction(
          label: '看日志',
          onPressed: widget.onOpenTerminal,
        ),
      ),
    );
    if (ok) {
      await widget.controller.startServer();
    }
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

        final effectiveEngine =
            (!cfg.useProotCompat && snap.tawcrootBinaryReady)
                ? 'tawcroot'
                : 'PRoot';

        return Scaffold(
          appBar: AppBar(title: const Text('容器环境与构建')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              const _SectionHeader(title: '容器运行引擎'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        effectiveEngine == 'tawcroot'
                            ? Icons.bolt_rounded
                            : Icons.layers_outlined,
                        color: effectiveEngine == 'tawcroot'
                            ? AppTheme.successGreen
                            : AppTheme.warningAmber,
                      ),
                      title: Text(
                        effectiveEngine == 'tawcroot'
                            ? '当前引擎：tawcroot（默认高性能）'
                            : '当前引擎：PRoot（兼容模式）',
                      ),
                      subtitle: Text(
                        snap.tawcrootBinaryReady
                            ? '基于 systrap 的免 Root 容器方案，文件系统与进程开销远低于 PRoot'
                            : '当前设备架构 (${snap.arch}) 未内置 tawcroot，已自动回退 PRoot',
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('兼容模式（切换回 PRoot 引擎）'),
                      subtitle: Text(
                        cfg.useProotCompat
                            ? '已开启：将使用 PRoot 兼容引擎运行（重启服务端生效）'
                            : '已关闭：优先使用 tawcroot 方案；如遇设备内核不兼容可开启此项',
                      ),
                      value: cfg.useProotCompat,
                      onChanged: (v) async {
                        await widget.controller
                            .updateConfig(cfg.copyWith(useProotCompat: v));
                        if (!context.mounted) return;
                        final isRunning = widget.controller.snapshot.serverRunning;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              v
                                  ? '已开启 PRoot 兼容模式，重启服务端后生效'
                                  : '已切回默认 tawcroot 引擎，重启服务端后生效',
                            ),
                            action: isRunning
                                ? SnackBarAction(
                                    label: '立即重启',
                                    onPressed: () {
                                      widget.controller.restartServer();
                                    },
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const _SectionHeader(title: '启动与挂载'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('启动应用时自动启动服务端'),
                      subtitle: const Text('每次打开自动拉起 PRoot 后端'),
                      value: cfg.autoStart,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(autoStart: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('挂载手机存储 (/sdcard)'),
                      subtitle: const Text('允许 PRoot 环境访问 /sdcard（重启生效）'),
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
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('就绪后自动进入工作台'),
                      subtitle: const Text('服务端 HTTP 就绪后直接打开 WebView 工作台'),
                      value: cfg.autoOpenWorkspace,
                      onChanged: (v) => widget.controller
                          .updateConfig(cfg.copyWith(autoOpenWorkspace: v)),
                    ),
                  ],
                ),
              ),
              const _SectionHeader(title: '服务端与源码'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '监听端口'),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '部署固定以生产模式启动：插件从 npm 安装，本身就是编译好的产物，'
                        '无需在设备上再做构建。安装与更新都按 yumeri.json 的插件清单进行，'
                        '不再克隆仓库；插件版本在「插件管理」中查看与升级。',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.55,
                          color: Colors.white.withValues(alpha: 0.5),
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
              const _SectionHeader(title: '构建与配置'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: widget.controller.isBuilding
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.2),
                            )
                          : const Icon(Icons.build_rounded),
                      title: Text(widget.controller.isBuilding
                          ? '正在按依赖顺序构建...'
                          : '手动构建 Veloce Lab'),
                      subtitle: const Text(
                        '执行 yarn workspaces foreach -At run build',
                      ),
                      trailing: widget.controller.isBuilding
                          ? TextButton(
                              onPressed: widget.onOpenTerminal,
                              child: const Text('看日志'),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: widget.controller.isBuilding ||
                              !snap.veloceInstalled
                          ? null
                          : () async {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('已开始按依赖顺序构建'),
                                  action: SnackBarAction(
                                    label: '看日志',
                                    onPressed: widget.onOpenTerminal,
                                  ),
                                ),
                              );
                              final ok =
                                  await widget.controller.buildVeloceLab();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(ok
                                        ? '构建成功！'
                                        : '构建失败，请前往终端查看日志'),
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
              const _SectionHeader(title: '修复与重装'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: widget.controller.isReinstalling
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.2),
                            )
                          : Icon(Icons.restore_rounded,
                              color: AppTheme.primarySeed),
                      title: const Text('重装 Veloce Lab 本体'),
                      subtitle: const Text(
                        '按 yumeri.json 重新安装插件，保留 data 目录（数据库、文件与记忆）',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: widget.controller.isReinstalling
                          ? null
                          : () => _confirmReinstall(keepData: true),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.settings_backup_restore_rounded,
                          color: AppTheme.warningAmber),
                      title: const Text('重装并清空 data 目录'),
                      subtitle: const Text('本体与数据一起重建，用于数据损坏时彻底重来'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: widget.controller.isReinstalling
                          ? null
                          : () => _confirmReinstall(keepData: false),
                    ),
                  ],
                ),
              ),
              const _SectionHeader(title: '危险操作'),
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
                  subtitle: const Text('清空 Ubuntu rootfs 与 Veloce Lab，重新安装'),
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

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

/// Live preview of the selected accent colour, so the effect is visible
/// before leaving the page.
class _ThemePreview extends StatelessWidget {
  final Color color;

  const _ThemePreview({required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '预览',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: color,
                  child: const Icon(Icons.bolt_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Veloce Lab Go',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '主色 #${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: () {},
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.black87,
                  ),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('主要按钮'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(
                    foregroundColor: color,
                    side: BorderSide(color: color.withValues(alpha: 0.6)),
                  ),
                  child: const Text('次要按钮'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

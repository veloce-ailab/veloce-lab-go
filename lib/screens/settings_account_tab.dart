import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/settings_models.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Account screen mirroring the web console's `设置 → 账户`.
///
/// The web page edits the profile and the avatar; the avatar upload endpoint is
/// not part of the served API surface, so this page changes the profile text
/// fields and the session (login / sign-out) instead, and says so plainly.
class SettingsAccountTab extends StatefulWidget {
  final SettingsController settingsController;
  final ChatController chatController;
  final InstanceController instanceController;

  const SettingsAccountTab({
    super.key,
    required this.settingsController,
    required this.chatController,
    required this.instanceController,
  });

  @override
  State<SettingsAccountTab> createState() => _SettingsAccountTabState();
}

class _SettingsAccountTabState extends State<SettingsAccountTab> {
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _savingProfile = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    widget.settingsController.addListener(_syncFields);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.settingsController.refreshProfile();
    });
  }

  @override
  void dispose() {
    widget.settingsController.removeListener(_syncFields);
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _syncFields() {
    final profile = widget.settingsController.profile;
    if (profile == null || _editing) return;
    _usernameCtrl.text = profile.username;
    _emailCtrl.text = profile.email;
    _phoneCtrl.text = profile.phone ?? '';
  }

  Future<void> _showLoginDialog() async {
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('登录 Veloce Lab'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: userCtrl,
              decoration: const InputDecoration(labelText: '用户名或邮箱'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '密码'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final success = await widget.settingsController
                  .login(userCtrl.text.trim(), passCtrl.text);
              if (ctx.mounted) Navigator.of(ctx).pop(success);
            },
            child: const Text('登录'),
          ),
        ],
      ),
    );
    userCtrl.dispose();
    passCtrl.dispose();
    if (!mounted) return;
    if (ok == true) {
      showSettingsSnack(context, '登录成功');
    } else if (ok == false) {
      showSettingsSnack(
        context,
        widget.chatController.errorMessage ?? '登录失败，请检查用户名或密码',
      );
    }
  }

  Future<void> _saveProfile() async {
    final username = _usernameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    if (username.isNotEmpty && username.length < 3) {
      showSettingsSnack(context, '用户名至少需要 3 个字符');
      return;
    }
    if (email.isNotEmpty && !email.contains('@')) {
      showSettingsSnack(context, '邮箱格式不正确');
      return;
    }
    setState(() => _savingProfile = true);
    final error = await widget.settingsController.updateProfile(
      username: username.isEmpty ? null : username,
      email: email.isEmpty ? null : email,
      phone: _phoneCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _savingProfile = false;
      _editing = error != null;
    });
    showSettingsSnack(context, error ?? '账户资料已保存');
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('退出后需要重新登录才能查看会话与模型列表，本地 PRoot 实例不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.settingsController.logout();
    if (!mounted) return;
    showSettingsSnack(context, '已退出登录');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.settingsController,
        widget.chatController,
        widget.instanceController,
      ]),
      builder: (context, _) {
        final ctrl = widget.settingsController;
        final profile = ctrl.profile;
        final needsLogin =
            ctrl.profileError != null || widget.chatController.authRequired;

        return Scaffold(
          appBar: AppBar(title: const Text('账户')),
          body: RefreshIndicator(
            onRefresh: ctrl.refreshProfile,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (!widget.instanceController.httpHealthy)
                  const SettingsStateView(
                    icon: Icons.cloud_off_rounded,
                    title: '服务端未运行',
                    detail: '启动本地 PRoot 实例或切换到远程实例后即可查看账户信息。',
                  ),
                if (ctrl.profileError != null && !needsLogin)
                  SettingsErrorCard(message: ctrl.profileError!),
                if (needsLogin)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    color: AppTheme.warningAmber.withValues(alpha: 0.10),
                    child: ListTile(
                      leading: const Icon(Icons.lock_outline_rounded,
                          color: AppTheme.warningAmber),
                      title: const Text('需要登录'),
                      subtitle: Text(
                        ctrl.profileError ?? '当前实例开启了账号认证',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: FilledButton(
                        onPressed: _showLoginDialog,
                        child: const Text('登录'),
                      ),
                    ),
                  ),
                if (ctrl.loadingProfile && profile == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (profile != null) ...[
                  _ProfileHero(profile: profile),
                  const SettingsSectionHeader(title: '基本资料'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _usernameCtrl,
                            enabled: _editing,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: '用户名',
                              hintText: '至少 3 个字符',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _emailCtrl,
                            enabled: _editing,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: '邮箱',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _phoneCtrl,
                            enabled: _editing,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: '手机号（可选）',
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              if (_editing)
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _editing = false;
                                      _syncFields();
                                    });
                                  },
                                  child: const Text('取消'),
                                ),
                              const Spacer(),
                              if (!_editing)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      setState(() => _editing = true),
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 17),
                                  label: const Text('编辑资料'),
                                )
                              else
                                FilledButton.icon(
                                  onPressed:
                                      _savingProfile ? null : _saveProfile,
                                  icon: _savingProfile
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : const Icon(Icons.save_rounded,
                                          size: 17),
                                  label: const Text('保存'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SettingsSectionHeader(title: '账户状态'),
                  Card(
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: Icons.verified_user_outlined,
                          label: '角色',
                          value: profile.isAdmin ? '管理员' : '普通用户',
                        ),
                        const Divider(height: 1),
                        _InfoRow(
                          icon: Icons.speed_rounded,
                          label: '权限等级',
                          value: '${profile.permissionLevel}',
                        ),
                        const Divider(height: 1),
                        _InfoRow(
                          icon: Icons.password_rounded,
                          label: '密码',
                          value: profile.hasPassword ? '已设置' : '未设置',
                        ),
                        if (profile.createdAt.isNotEmpty) ...[
                          const Divider(height: 1),
                          _InfoRow(
                            icon: Icons.event_outlined,
                            label: '注册时间',
                            value: _formatDate(profile.createdAt),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SettingsSectionHeader(title: '会话'),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.logout_rounded,
                          color: AppTheme.dangerRed),
                      title: const Text(
                        '退出登录',
                        style: TextStyle(color: AppTheme.dangerRed),
                      ),
                      subtitle: const Text('清除本机保存的会话 Cookie'),
                      onTap: _confirmLogout,
                    ),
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

String _formatDate(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final local = parsed.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

class _ProfileHero extends StatelessWidget {
  final UserProfileItem profile;

  const _ProfileHero({required this.profile});

  @override
  Widget build(BuildContext context) {
    final display = profile.displayName;
    final initials = display.isEmpty
        ? '?'
        : display.characters.take(2).toString().toUpperCase();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.primarySeed, AppTheme.accentViolet],
                ),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initials,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    display,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    profile.email,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            Chip(
              label: Text(profile.isAdmin ? '管理员' : '用户'),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 19, color: Colors.white54),
      title: Text(label, style: const TextStyle(fontSize: 13.5)),
      trailing: SelectableText(
        value,
        style: TextStyle(
          fontSize: 13,
          color: Colors.white.withValues(alpha: 0.75),
        ),
      ),
    );
  }
}

/// Password change lives with the account on the web console as well; the
/// server route is optional, so an unavailable endpoint is reported as such.
class SettingsSecurityPage extends StatefulWidget {
  final SettingsController settingsController;

  const SettingsSecurityPage({super.key, required this.settingsController});

  @override
  State<SettingsSecurityPage> createState() => _SettingsSecurityPageState();
}

class _SettingsSecurityPageState extends State<SettingsSecurityPage> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_newCtrl.text.length < 6) {
      showSettingsSnack(context, '新密码至少需要 6 个字符');
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      showSettingsSnack(context, '两次输入的新密码不一致');
      return;
    }
    setState(() => _saving = true);
    final error = await widget.settingsController.changePassword(
      currentPassword: _currentCtrl.text,
      newPassword: _newCtrl.text,
      emailCode: _codeCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error == null) {
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
      _codeCtrl.clear();
      showSettingsSnack(context, '密码已修改');
    } else {
      showSettingsSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('安全')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.key_rounded, size: 18),
                      SizedBox(width: 8),
                      Text(
                        '修改密码',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _currentCtrl,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: '当前密码'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '新密码',
                      hintText: '至少 6 个字符',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmCtrl,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: '确认新密码'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _codeCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: '邮箱验证码（可选）',
                      hintText: '实例要求邮箱验证时填写',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.lock_reset_rounded, size: 18),
                      label: const Text('更新密码'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SettingsSectionHeader(title: '说明'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '密码接口由服务端的认证插件提供，部分构建可能未开放。'
                '若提示接口不可用，请在 Web 控制台的「设置 → 安全」中修改。',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
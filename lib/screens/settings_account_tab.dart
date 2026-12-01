import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/settings_models.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../services/settings_controller.dart';
import '../services/veloce_api_modules_ext.dart';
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

  Future<void> _showRegisterDialog() async {
    final userCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('注册新账号'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: userCtrl,
              decoration: const InputDecoration(labelText: '用户名'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: '邮箱'),
            ),
            const SizedBox(height: 8),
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
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('注册'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await widget.chatController.api.registerUser(
          username: userCtrl.text.trim(),
          email: emailCtrl.text.trim(),
          password: passCtrl.text,
        );
        if (mounted) {
          showSettingsSnack(context, '注册成功，请登录');
        }
      } catch (e) {
        if (mounted) showSettingsSnack(context, '注册失败: $e');
      }
    }
    userCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _uploadAvatar() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      imageQuality: 85,
    );
    if (picked == null) return;
    try {
      final bytes = await picked.readAsBytes();
      await widget.chatController.api.uploadUserAvatar(
        bytes: bytes,
        filename: picked.name,
      );
      await widget.settingsController.refreshProfile();
      if (mounted) showSettingsSnack(context, '头像已更新');
    } catch (e) {
      if (mounted) showSettingsSnack(context, '上传头像失败: $e');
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
                      trailing: Wrap(
                        spacing: 6,
                        children: [
                          TextButton(
                            onPressed: _showRegisterDialog,
                            child: const Text('注册'),
                          ),
                          FilledButton(
                            onPressed: _showLoginDialog,
                            child: const Text('登录'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (ctrl.loadingProfile && profile == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (profile != null) ...[
                  _ProfileHero(
                    profile: profile,
                    onTapAvatar: _uploadAvatar,
                  ),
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
  final VoidCallback? onTapAvatar;

  const _ProfileHero({required this.profile, this.onTapAvatar});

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
            GestureDetector(
              onTap: onTapAvatar,
              child: Stack(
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
                  if (onTapAvatar != null)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.camera_alt_outlined, size: 12),
                      ),
                    ),
                ],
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
  bool _sendingCode = false;
  List<Map<String, dynamic>> _identities = const [];
  List<Map<String, dynamic>> _passkeys = const [];

  @override
  void initState() {
    super.initState();
    _loadSecurityExtras();
  }

  Future<void> _loadSecurityExtras() async {
    final api = widget.settingsController.chatController.api;
    try {
      final ids = await api.fetchExternalIdentities();
      if (mounted) setState(() => _identities = ids);
    } catch (_) {}
    try {
      final pks = await api.fetchPasskeys();
      if (mounted) setState(() => _passkeys = pks);
    } catch (_) {}
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendEmailCode() async {
    setState(() => _sendingCode = true);
    final error = await widget.settingsController.sendPasswordEmailCode();
    if (!mounted) return;
    setState(() => _sendingCode = false);
    showSettingsSnack(context, error ?? '验证码已发送到绑定邮箱');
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: '邮箱验证码（可选）',
                            hintText: '实例要求邮箱验证时填写',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton(
                          onPressed: _sendingCode ? null : _sendEmailCode,
                          child: _sendingCode
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Text('发送验证码'),
                        ),
                      ),
                    ],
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
          const SettingsSectionHeader(title: '外部账号绑定 (Google / OIDC)'),
          Card(
            child: _identities.isEmpty
                ? const ListTile(
                    dense: true,
                    title: Text('暂无绑定的外部身份'),
                    subtitle: Text('若实例启用了 Google / OIDC，可在 Web 端完成授权绑定'),
                  )
                : Column(
                    children: [
                      for (final id in _identities)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.link_rounded, size: 19),
                          title: Text((id['provider'] ?? 'OIDC').toString()),
                          subtitle: Text(
                            (id['email_at_link_time'] ?? id['subject'] ?? '')
                                .toString(),
                          ),
                          trailing: TextButton(
                            onPressed: () async {
                              try {
                                await widget
                                    .settingsController.chatController.api
                                    .unbindExternalIdentity(
                                        id['id'].toString());
                                await _loadSecurityExtras();
                                if (context.mounted) {
                                  showSettingsSnack(context, '已解绑');
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  showSettingsSnack(context, '解绑失败: $e');
                                }
                              }
                            },
                            child: const Text('解绑',
                                style: TextStyle(color: AppTheme.dangerRed)),
                          ),
                        ),
                    ],
                  ),
          ),
          const SettingsSectionHeader(title: 'Passkey (WebAuthn)'),
          Card(
            child: _passkeys.isEmpty
                ? const ListTile(
                    dense: true,
                    title: Text('暂无已注册 Passkey'),
                    subtitle: Text('可在支持的浏览器中注册新的 Passkey'),
                  )
                : Column(
                    children: [
                      for (final pk in _passkeys)
                        ListTile(
                          dense: true,
                          leading:
                              const Icon(Icons.fingerprint_rounded, size: 20),
                          title: Text((pk['name'] ?? 'Passkey').toString()),
                          subtitle: Text((pk['created_at'] ?? '').toString()),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: AppTheme.dangerRed),
                            onPressed: () async {
                              try {
                                await widget
                                    .settingsController.chatController.api
                                    .deletePasskey(pk['id'].toString());
                                await _loadSecurityExtras();
                              } catch (e) {
                                if (context.mounted) {
                                  showSettingsSnack(context, '删除失败: $e');
                                }
                              }
                            },
                          ),
                        ),
                    ],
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
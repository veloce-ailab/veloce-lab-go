import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Admin Users Management (`/settings/users`).
class SettingsAdminUsersPage extends StatefulWidget {
  final ChatController chatController;

  const SettingsAdminUsersPage({super.key, required this.chatController});

  @override
  State<SettingsAdminUsersPage> createState() => _SettingsAdminUsersPageState();
}

class _SettingsAdminUsersPageState extends State<SettingsAdminUsersPage> {
  List<Map<String, dynamic>> _users = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.chatController.api.fetchAdminUsers();
      if (mounted) setState(() => _users = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createOrEditUser([Map<String, dynamic>? existing]) async {
    final userCtrl =
        TextEditingController(text: (existing?['username'] ?? '').toString());
    final emailCtrl =
        TextEditingController(text: (existing?['email'] ?? '').toString());
    final passCtrl = TextEditingController();
    bool isAdmin = existing?['is_admin'] == true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建用户' : '编辑用户'),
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
                decoration: const InputDecoration(labelText: '邮箱'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: existing == null ? '密码' : '重置密码（留空不改）',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('管理员权限'),
                value: isAdmin,
                onChanged: (v) => setD(() => isAdmin = v),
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
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        if (existing == null) {
          await widget.chatController.api.createAdminUser({
            'username': userCtrl.text.trim(),
            'email': emailCtrl.text.trim(),
            'password': passCtrl.text,
            'is_admin': isAdmin,
            'permission_level': isAdmin ? 100 : 10,
          });
        } else {
          await widget.chatController.api.updateAdminUser({
            'id': existing['id'],
            'username': userCtrl.text.trim(),
            'email': emailCtrl.text.trim(),
            if (passCtrl.text.isNotEmpty) 'password': passCtrl.text,
            'is_admin': isAdmin,
            'permission_level': isAdmin ? 100 : 10,
          });
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    userCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('用户管理'),
        actions: [
          IconButton(
            tooltip: '新建用户',
            onPressed: () => _createOrEditUser(),
            icon: const Icon(Icons.person_add_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: _users.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final u = _users[i];
                    final admin = u['is_admin'] == true;
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          admin
                              ? Icons.admin_panel_settings_outlined
                              : Icons.person_outline_rounded,
                          color: admin ? AppTheme.warningAmber : null,
                        ),
                        title: Text((u['username'] ?? '').toString()),
                        subtitle: Text(
                            '${u['email'] ?? ""} · 权限 ${u['permission_level'] ?? 10}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: AppTheme.dangerRed),
                          onPressed: () async {
                            try {
                              await widget.chatController.api
                                  .deleteAdminUser(u['id']);
                              await _load();
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('删除失败: $e')));
                              }
                            }
                          },
                        ),
                        onTap: () => _createOrEditUser(u),
                      ),
                    );
                  },
                ),
    );
  }
}

/// System Proxy Settings (`/settings/system`) & Onboarding Guide (`/settings/guide`).
class SettingsSystemAndGuidePage extends StatefulWidget {
  final ChatController chatController;

  const SettingsSystemAndGuidePage({super.key, required this.chatController});

  @override
  State<SettingsSystemAndGuidePage> createState() =>
      _SettingsSystemAndGuidePageState();
}

class _SettingsSystemAndGuidePageState
    extends State<SettingsSystemAndGuidePage> {
  final _proxyCtrl = TextEditingController();
  bool _msgChannelEnabled = true;
  List<Map<String, dynamic>> _guideSteps = const [];
  bool _loading = true;
  bool _saving = false;
  bool _proxyAvailable = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _proxyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final sys = await widget.chatController.api.fetchSystemSettings();
      _proxyCtrl.text = (sys['http_proxy'] ?? '').toString();
      _msgChannelEnabled = sys['message_channel_enabled'] != false;
      _proxyAvailable = true;
    } catch (_) {
      _proxyAvailable = false;
    }
    try {
      _guideSteps = await widget.chatController.api.fetchGuideSteps();
    } catch (_) {
      _guideSteps = const [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveSystem() async {
    setState(() => _saving = true);
    try {
      await widget.chatController.api.updateSystemSettings({
        'http_proxy': _proxyCtrl.text.trim(),
        'message_channel_enabled': _msgChannelEnabled,
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('系统设置已保存')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('保存失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('系统设置与引导')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('网络代理与全局开关',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _proxyCtrl,
                          enabled: _proxyAvailable,
                          decoration: const InputDecoration(
                            labelText: 'HTTP 代理地址 (http_proxy)',
                            hintText: 'http://127.0.0.1:7890',
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('启用外部消息渠道'),
                          value: _msgChannelEnabled,
                          onChanged: _proxyAvailable
                              ? (v) => setState(() => _msgChannelEnabled = v)
                              : null,
                        ),
                        if (!_proxyAvailable)
                          const Text(
                            '当前服务端构建未开放 /api/settings 代理配置接口。',
                            style: TextStyle(fontSize: 12),
                          )
                        else
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveSystem,
                              child: const Text('保存系统设置'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('新手引导检查清单',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        if (_guideSteps.isEmpty)
                          const Text('暂无引导步骤或服务端未启用 guide 插件')
                        else
                          for (final step in _guideSteps)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                step['done'] == true
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: step['done'] == true
                                    ? AppTheme.successGreen
                                    : Colors.grey,
                              ),
                              title: Text((step['id'] ?? '').toString()),
                              subtitle: Text((step['detail'] ?? step['path'] ?? '')
                                  .toString()),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

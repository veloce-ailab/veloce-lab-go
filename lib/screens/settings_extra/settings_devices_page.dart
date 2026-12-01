import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native Connector Devices (`connector`), SSH Device add (`device-ssh`),
/// and Connector Credentials (`/settings/credentials`).
class SettingsDevicesPage extends StatefulWidget {
  final ChatController chatController;

  const SettingsDevicesPage({super.key, required this.chatController});

  @override
  State<SettingsDevicesPage> createState() => _SettingsDevicesPageState();
}

class _SettingsDevicesPageState extends State<SettingsDevicesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _devices = const [];
  List<Map<String, dynamic>> _creds = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.chatController.api
            .fetchDeviceDetails()
            .catchError((_) => const <Map<String, dynamic>>[]),
        widget.chatController.api
            .fetchConnectorCredentials()
            .catchError((_) => const <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        setState(() {
          _devices = results[0];
          _creds = results[1];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createPairingToken() async {
    final nameCtrl = TextEditingController();
    final remarkCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('生成设备配对 Token'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: '设备名称'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: remarkCtrl,
              decoration: const InputDecoration(labelText: '备注（可选）'),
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
            child: const Text('生成'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final res = await widget.chatController.api.createDeviceToken(
          name: nameCtrl.text.trim().isEmpty ? '新设备' : nameCtrl.text.trim(),
          remark: remarkCtrl.text.trim(),
        );
        final token = (res['token'] ?? '').toString();
        if (mounted && token.isNotEmpty) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('配对 Token（仅显示一次）'),
              content: SelectableText(
                token,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              ),
              actions: [
                FilledButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: token));
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('复制并关闭'),
                ),
              ],
            ),
          );
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('生成失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    remarkCtrl.dispose();
  }

  Future<void> _addSshDevice() async {
    final labelCtrl = TextEditingController();
    final hostCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '22');
    final userCtrl = TextEditingController(text: 'root');
    final passCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加 SSH 远程设备'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: '设备名称/标签'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: hostCtrl,
                decoration: const InputDecoration(labelText: '主机地址'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: '用户名'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '端口'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '密码（可选）'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: keyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '私钥 PEM（可选）'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('连接并添加'),
          ),
        ],
      ),
    );
    if (ok == true && hostCtrl.text.trim().isNotEmpty) {
      try {
        await widget.chatController.api.connectSsh(
          host: hostCtrl.text.trim(),
          port: int.tryParse(portCtrl.text.trim()) ?? 22,
          username: userCtrl.text.trim(),
          password: passCtrl.text,
          privateKey: keyCtrl.text,
          label: labelCtrl.text.trim(),
        );
        await _load();
        await widget.chatController.syncAll();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('添加 SSH 设备失败: $e')));
        }
      }
    }
    labelCtrl.dispose();
    hostCtrl.dispose();
    portCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
    keyCtrl.dispose();
  }

  Future<void> _editCredential([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final keyCtrl =
        TextEditingController(text: (existing?['key'] ?? '').toString());
    final valCtrl = TextEditingController();
    String type = (existing?['type'] ?? 'env').toString();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? '新建连接器凭证' : '编辑连接器凭证'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: '名称'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: keyCtrl,
              decoration: const InputDecoration(labelText: '键名 (Key)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: valCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: existing == null ? '值 (Secret)' : '新值（留空不改）',
              ),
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
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final body = <String, dynamic>{
        'name': nameCtrl.text.trim(),
        'type': type,
        'key': keyCtrl.text.trim(),
        if (valCtrl.text.isNotEmpty) 'value': valCtrl.text,
      };
      try {
        if (existing == null) {
          await widget.chatController.api.createConnectorCredential(body);
        } else {
          await widget.chatController.api
              .updateConnectorCredential(existing['id'].toString(), body);
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    keyCtrl.dispose();
    valCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设备与连接器'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '设备 (${_devices.length})'),
            Tab(text: '凭证 (${_creds.length})'),
          ],
        ),
        actions: [
          if (_tabCtrl.index == 0) ...[
            IconButton(
              tooltip: '添加 SSH 设备',
              onPressed: _addSshDevice,
              icon: const Icon(Icons.terminal_rounded),
            ),
            IconButton(
              tooltip: '生成配对 Token',
              onPressed: _createPairingToken,
              icon: const Icon(Icons.add_rounded),
            ),
          ] else
            IconButton(
              tooltip: '新建凭证',
              onPressed: () => _editCredential(),
              icon: const Icon(Icons.add_rounded),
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
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _devices.isEmpty
                        ? const Center(child: Text('暂无已注册设备'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _devices.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final d = _devices[i];
                              final online = d['online'] == true;
                              final id = d['id'].toString();
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    Icons.devices_other_rounded,
                                    color: online
                                        ? AppTheme.successGreen
                                        : Colors.grey,
                                  ),
                                  title: Text(
                                      (d['name'] ?? d['hostname'] ?? id)
                                          .toString()),
                                  subtitle: Text(
                                    '${online ? "在线" : "离线"} · ${d['os'] ?? ""} ${d['arch'] ?? ""}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.dangerRed),
                                    onPressed: () async {
                                      await widget.chatController.api
                                          .deleteDevice(id);
                                      await _load();
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                    _creds.isEmpty
                        ? const Center(child: Text('暂无连接器凭证'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _creds.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final c = _creds[i];
                              return Card(
                                child: ListTile(
                                  leading: const Icon(Icons.vpn_key_outlined),
                                  title: Text((c['name'] ?? '').toString()),
                                  subtitle: Text(
                                      '${c['key'] ?? ""} (${c['type'] ?? "env"})'),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.dangerRed),
                                    onPressed: () async {
                                      await widget.chatController.api
                                          .deleteConnectorCredential(
                                              c['id'].toString());
                                      await _load();
                                    },
                                  ),
                                  onTap: () => _editCredential(c),
                                ),
                              );
                            },
                          ),
                  ],
                ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native External Message Channels (`channel` / `/settings/message-channel`).
class SettingsMessageChannelsPage extends StatefulWidget {
  final ChatController chatController;

  const SettingsMessageChannelsPage({super.key, required this.chatController});

  @override
  State<SettingsMessageChannelsPage> createState() =>
      _SettingsMessageChannelsPageState();
}

class _SettingsMessageChannelsPageState
    extends State<SettingsMessageChannelsPage> {
  List<Map<String, dynamic>> _channels = const [];
  bool _loading = true;
  String? _error;

  static const _providers = [
    'telegram',
    'discord',
    'qq',
    'onebot',
    'weixin',
    'tencent_channel',
  ];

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
      final list = await widget.chatController.api.fetchMessageChannels();
      if (mounted) setState(() => _channels = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editChannel([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final tokenCtrl = TextEditingController();
    final modelCtrl = TextEditingController(
        text: (existing?['default_model'] ?? '').toString());
    final promptCtrl = TextEditingController(
        text: (existing?['system_prompt'] ?? '').toString());
    String provider = (existing?['provider'] ?? 'telegram').toString();
    if (!_providers.contains(provider)) provider = 'telegram';
    bool enabled = existing?['enabled'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建消息渠道' : '编辑消息渠道'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  DropdownButtonFormField<String>(
                    initialValue: provider,
                    decoration: const InputDecoration(labelText: '平台类型'),
                    items: _providers
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) => setD(() => provider = v ?? 'telegram'),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '渠道名称'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: tokenCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: existing == null ? 'Bot Token' : '新 Bot Token（留空不改）',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(labelText: '默认模型（可选）'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: promptCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '系统提示词（可选）'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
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
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final body = <String, dynamic>{
        'provider': provider,
        'name': nameCtrl.text.trim().isEmpty ? provider : nameCtrl.text.trim(),
        if (tokenCtrl.text.trim().isNotEmpty) 'bot_token': tokenCtrl.text.trim(),
        'default_model': modelCtrl.text.trim(),
        'system_prompt': promptCtrl.text.trim(),
        'enabled': enabled,
      };
      try {
        if (existing == null) {
          await widget.chatController.api.createMessageChannel(body);
        } else {
          await widget.chatController.api
              .updateMessageChannel(existing['id'].toString(), body);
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
    tokenCtrl.dispose();
    modelCtrl.dispose();
    promptCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('外部消息渠道'),
        actions: [
          IconButton(
            tooltip: '添加渠道',
            onPressed: () => _editChannel(),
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _channels.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('暂无外部消息渠道配置')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _channels.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final c = _channels[i];
                            final id = c['id'].toString();
                            final enabled = c['enabled'] != false;
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  Icons.forum_outlined,
                                  color: enabled
                                      ? AppTheme.primarySeed
                                      : Colors.grey,
                                ),
                                title: Text(
                                    '${c['name'] ?? c['provider']} (${c['provider']})'),
                                subtitle: Text(
                                  (c['default_model'] ?? '').toString().isNotEmpty
                                      ? '默认模型: ${c['default_model']}'
                                      : (enabled ? '已启用' : '已停用'),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Switch(
                                      value: enabled,
                                      onChanged: (v) async {
                                        await widget.chatController.api
                                            .toggleMessageChannel(id, v);
                                        await _load();
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppTheme.dangerRed),
                                      onPressed: () async {
                                        await widget.chatController.api
                                            .deleteMessageChannel(id);
                                        await _load();
                                      },
                                    ),
                                  ],
                                ),
                                onTap: () => _editChannel(c),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

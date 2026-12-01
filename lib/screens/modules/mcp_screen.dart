import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native MCP Servers management (`mcp`).
class McpServersScreen extends StatefulWidget {
  final ChatController chatController;

  const McpServersScreen({super.key, required this.chatController});

  @override
  State<McpServersScreen> createState() => _McpServersScreenState();
}

class _McpServersScreenState extends State<McpServersScreen> {
  List<Map<String, dynamic>> _servers = const [];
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
      final list = await widget.chatController.api.fetchMcpServerDetails();
      if (mounted) setState(() => _servers = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editServer([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final urlCtrl =
        TextEditingController(text: (existing?['url'] ?? '').toString());
    final cfgCtrl = TextEditingController(
      text: existing?['config'] is Map
          ? const JsonEncoder.withIndent('  ').convert(existing!['config'])
          : '{}',
    );
    bool enabled = existing?['enabled'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '添加 MCP 服务器' : '编辑 MCP 服务器'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '名称'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'SSE / HTTP URL（可选）',
                    hintText: 'https://...',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
                ),
                TextField(
                  controller: cfgCtrl,
                  maxLines: 6,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'JSON 配置 (command/args/env/headers)',
                    alignLabelWithHint: true,
                  ),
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
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        Map<String, dynamic> cfg = {};
        if (cfgCtrl.text.trim().isNotEmpty) {
          final parsed = jsonDecode(cfgCtrl.text);
          if (parsed is Map) cfg = Map<String, dynamic>.from(parsed);
        }
        await widget.chatController.api.upsertMcpServers([
          {
            if (existing?['id'] != null) 'id': existing!['id'],
            'name': nameCtrl.text.trim(),
            'url': urlCtrl.text.trim(),
            'enabled': enabled,
            'config': cfg,
          }
        ]);
        await _load();
        await widget.chatController.syncAll();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    urlCtrl.dispose();
    cfgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MCP 服务器'),
        actions: [
          IconButton(
            tooltip: '添加 MCP 服务器',
            onPressed: () => _editServer(),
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
                  child: _servers.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('暂无 MCP 服务器，点击右上角「+」添加')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _servers.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final s = _servers[i];
                            final enabled = s['enabled'] != false;
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  Icons.cable_rounded,
                                  color: enabled
                                      ? AppTheme.primarySeed
                                      : Colors.grey,
                                ),
                                title: Text((s['name'] ?? 'MCP').toString()),
                                subtitle: Text(
                                  (s['url'] ?? '').toString().isNotEmpty
                                      ? s['url'].toString()
                                      : 'Stdio / 自定义配置',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      color: AppTheme.dangerRed),
                                  onPressed: () async {
                                    await widget.chatController.api
                                        .deleteMcpServer(s['id'].toString());
                                    await _load();
                                    await widget.chatController.syncAll();
                                  },
                                ),
                                onTap: () => _editServer(s),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

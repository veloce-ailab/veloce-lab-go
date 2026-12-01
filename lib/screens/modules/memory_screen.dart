import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Long-term Memory management (`memory`).
class MemoryScreen extends StatefulWidget {
  final ChatController chatController;

  const MemoryScreen({super.key, required this.chatController});

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  List<Map<String, dynamic>> _memories = const [];
  bool _loading = true;
  String? _error;

  static const _kinds = [
    'profile',
    'preferences',
    'facts',
    'projects',
    'rules',
    'scratch',
    'custom',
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
      final list = await widget.chatController.api.fetchMemories();
      if (mounted) setState(() => _memories = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editMemory([Map<String, dynamic>? existing]) async {
    final titleCtrl =
        TextEditingController(text: (existing?['title'] ?? '').toString());
    final contentCtrl = TextEditingController();
    String kind = (existing?['kind'] ?? 'facts').toString();
    if (!_kinds.contains(kind)) kind = 'facts';
    String scope = (existing?['scope'] ?? 'global').toString();
    bool enabled = existing?['enabled'] != false;

    if (existing != null) {
      try {
        final detail = await widget.chatController.api
            .fetchMemoryDetail(existing['id'].toString());
        contentCtrl.text = (detail['content'] ?? '').toString();
      } catch (_) {}
    }
    if (!mounted) {
      titleCtrl.dispose();
      contentCtrl.dispose();
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建长期记忆' : '编辑长期记忆'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: '标题'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: '类别'),
                  items: _kinds
                      .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                      .toList(),
                  onChanged: (v) => setD(() => kind = v ?? 'facts'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: scope == 'agent' ? 'agent' : 'global',
                  decoration: const InputDecoration(labelText: '作用域'),
                  items: const [
                    DropdownMenuItem(value: 'global', child: Text('全局 (global)')),
                    DropdownMenuItem(value: 'agent', child: Text('助理 (agent)')),
                  ],
                  onChanged: (v) => setD(() => scope = v ?? 'global'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
                ),
                TextField(
                  controller: contentCtrl,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: '记忆内容 (Markdown)',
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
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      try {
        if (existing == null) {
          await widget.chatController.api.createMemory(
            title: titleCtrl.text.trim(),
            content: contentCtrl.text,
            kind: kind,
            scope: scope,
            enabled: enabled,
          );
        } else {
          await widget.chatController.api.updateMemory(
            existing['id'].toString(),
            title: titleCtrl.text.trim(),
            content: contentCtrl.text,
            kind: kind,
            scope: scope,
            enabled: enabled,
          );
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    titleCtrl.dispose();
    contentCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('长期记忆'),
        actions: [
          IconButton(
            tooltip: '新建记忆',
            onPressed: () => _editMemory(),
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
                  child: _memories.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('暂无长期记忆')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _memories.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final m = _memories[i];
                            final enabled = m['enabled'] != false;
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  Icons.psychology_outlined,
                                  color: enabled
                                      ? AppTheme.accentViolet
                                      : Colors.grey,
                                ),
                                title: Text((m['title'] ?? 'Memory').toString()),
                                subtitle: Text(
                                  '${m['kind'] ?? "facts"} · ${m['scope'] ?? "global"}'
                                  '${enabled ? "" : " · 已停用"}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      color: AppTheme.dangerRed),
                                  onPressed: () async {
                                    await widget.chatController.api
                                        .deleteMemory(m['id'].toString());
                                    await _load();
                                  },
                                ),
                                onTap: () => _editMemory(m),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class SettingsAgentsTab extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;

  const SettingsAgentsTab({
    super.key,
    required this.chatController,
    required this.instanceController,
  });

  @override
  State<SettingsAgentsTab> createState() => _SettingsAgentsTabState();
}

class _SettingsAgentsTabState extends State<SettingsAgentsTab> {
  List<AgentItem> _agents = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!widget.instanceController.httpHealthy) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.chatController.api.fetchAgents();
      if (mounted) setState(() => _agents = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAgentEditor([AgentItem? editing]) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final promptCtrl = TextEditingController(text: editing?.prompt ?? '');
    final modelCtrl = TextEditingController(
      text: editing?.defaultModel ?? widget.chatController.selectedModel,
    );
    int? selectedChannelId =
        editing?.userChannelId ?? widget.chatController.selectedChannelId;
    bool stream = editing?.stream ?? true;
    final catalog = widget.chatController.catalog;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final modelsForChannel = catalog
              .where((c) => selectedChannelId == null || c.id == selectedChannelId)
              .expand((c) => c.models)
              .toSet()
              .toList()
            ..sort();

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    editing == null ? '创建新助理' : '编辑助理 · ${editing.name}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '助理名称',
                      hintText: '例如：全栈开发助手 / 翻译官',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (catalog.isNotEmpty) ...[
                    DropdownButtonFormField<int?>(
                      initialValue: catalog.any((c) => c.id == selectedChannelId)
                          ? selectedChannelId
                          : null,
                      decoration: const InputDecoration(labelText: '默认渠道（可选）'),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('跟随会话默认渠道'),
                        ),
                        ...catalog.map((c) => DropdownMenuItem<int?>(
                              value: c.id,
                              child: Text(c.name),
                            )),
                      ],
                      onChanged: (v) => setModalState(() {
                        selectedChannelId = v;
                      }),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: modelCtrl,
                    decoration: InputDecoration(
                      labelText: '默认模型',
                      hintText: '例如：gpt-4o / deepseek-chat',
                      suffixIcon: modelsForChannel.isEmpty
                          ? null
                          : PopupMenuButton<String>(
                              tooltip: '从已有模型选择',
                              icon: const Icon(Icons.arrow_drop_down_rounded),
                              onSelected: (m) =>
                                  setModalState(() => modelCtrl.text = m),
                              itemBuilder: (_) => modelsForChannel
                                  .map((m) =>
                                      PopupMenuItem(value: m, child: Text(m)))
                                  .toList(),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: promptCtrl,
                    minLines: 4,
                    maxLines: 10,
                    decoration: const InputDecoration(
                      labelText: '系统提示词 (System Prompt)',
                      alignLabelWithHint: true,
                      hintText: '描述助理的角色设定、工作规范与输出风格...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('启用流式输出 (Stream)'),
                    value: stream,
                    onChanged: (v) => setModalState(() => stream = v),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('请填写助理名称')),
                            );
                            return;
                          }
                          try {
                            if (editing == null) {
                              await widget.chatController.api.createAgent(
                                name: name,
                                prompt: promptCtrl.text,
                                defaultModel: modelCtrl.text.trim(),
                                userChannelId: selectedChannelId,
                                stream: stream,
                              );
                            } else {
                              await widget.chatController.api.updateAgent(
                                editing.id,
                                name: name,
                                prompt: promptCtrl.text,
                                defaultModel: modelCtrl.text.trim(),
                                userChannelId: selectedChannelId,
                                stream: stream,
                              );
                            }
                            if (ctx.mounted) Navigator.of(ctx).pop(true);
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('保存失败: $e')),
                              );
                            }
                          }
                        },
                        child: const Text('保存'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    nameCtrl.dispose();
    promptCtrl.dispose();
    modelCtrl.dispose();

    if (saved == true) {
      await _load();
      await widget.chatController.syncAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.instanceController.httpHealthy) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('请先启动本地 PRoot 服务端后再管理助理。'),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAgentEditor(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('创建助理'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _agents.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  if (_error != null)
                    Card(
                      color: AppTheme.dangerRed.withValues(alpha: 0.14),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ),
                  for (final agent in _agents)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor:
                              AppTheme.primarySeed.withValues(alpha: 0.2),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppTheme.primarySeed,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                agent.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (agent.isDefault)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentViolet
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  '默认',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.accentViolet),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (agent.defaultModel.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  '模型: ${agent.defaultModel}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.lightBlueAccent),
                                ),
                              ),
                            if (agent.prompt.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  agent.prompt,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color:
                                        Colors.white.withValues(alpha: 0.6),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            if (action == 'edit') {
                              await _showAgentEditor(agent);
                            } else if (action == 'delete') {
                              try {
                                await widget.chatController.api
                                    .deleteAgent(agent.id);
                                await _load();
                                await widget.chatController.syncAll();
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('删除失败: $e')),
                                  );
                                }
                              }
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                                value: 'edit', child: Text('编辑助理')),
                            if (!agent.isDefault)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  '删除助理',
                                  style: TextStyle(color: AppTheme.dangerRed),
                                ),
                              ),
                          ],
                        ),
                        onTap: () => _showAgentEditor(agent),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

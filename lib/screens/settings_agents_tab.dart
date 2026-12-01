import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Agent management, mirroring the web console's `设置 → 助理`.
///
/// The web editor covers identity, capabilities (skills, MCP servers, knowledge
/// bases) and preset messages; this page edits the same fields through the same
/// `/api/user/advanced-chat/agents` endpoint so an agent created here behaves
/// identically in the WebView workbench.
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
    final skillIds = <String>{...?editing?.skillIds};
    final mcpIds = <String>{...?editing?.mcpServerIds};
    final knowledgeIds = <String>{...?editing?.knowledgeBaseIds};
    final presetMessages = <AgentPresetMessage>[...?editing?.presetMessages];
    final catalog = widget.chatController.catalog;
    final isDefaultAgent = editing?.isDefault == true;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final modelsForChannel = catalog
              .where((c) =>
                  selectedChannelId == null || c.id == selectedChannelId)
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
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.86,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          editing == null
                              ? '创建新助理'
                              : '编辑助理 · ${editing.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 4),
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
                            final presets = presetMessages
                                .where((m) => m.content.trim().isNotEmpty)
                                .toList();
                            if (editing == null) {
                              await widget.chatController.api.createAgent(
                                name: name,
                                prompt: promptCtrl.text,
                                defaultModel: modelCtrl.text.trim(),
                                userChannelId: selectedChannelId,
                                stream: stream,
                                skillIds: skillIds.toList(),
                                mcpServerIds: mcpIds.toList(),
                                knowledgeBaseIds: knowledgeIds.toList(),
                                presetMessages: presets,
                              );
                            } else {
                              await widget.chatController.api.updateAgent(
                                editing.id,
                                name: name,
                                prompt: promptCtrl.text,
                                defaultModel: modelCtrl.text.trim(),
                                userChannelId: selectedChannelId,
                                stream: stream,
                                skillIds: skillIds.toList(),
                                mcpServerIds: mcpIds.toList(),
                                knowledgeBaseIds: knowledgeIds.toList(),
                                presetMessages: presets,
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
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        if (isDefaultAgent)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              '这是内置的默认助理，名称不可修改，但提示词与能力可以调整。',
                              style: TextStyle(
                                fontSize: 12,
                                color:
                                    Colors.white.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                        TextField(
                          controller: nameCtrl,
                          enabled: !isDefaultAgent,
                          decoration: const InputDecoration(
                            labelText: '助理名称',
                            hintText: '例如：全栈开发助手 / 翻译官',
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (catalog.isNotEmpty) ...[
                          DropdownButtonFormField<int?>(
                            initialValue:
                                catalog.any((c) => c.id == selectedChannelId)
                                    ? selectedChannelId
                                    : null,
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: '默认渠道（可选）'),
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
                                    icon: const Icon(
                                        Icons.arrow_drop_down_rounded),
                                    onSelected: (m) =>
                                        setModalState(() => modelCtrl.text = m),
                                    itemBuilder: (_) => modelsForChannel
                                        .map((m) => PopupMenuItem(
                                            value: m, child: Text(m)))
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
                        const SizedBox(height: 4),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('启用流式输出 (Stream)'),
                          value: stream,
                          onChanged: (v) =>
                              setModalState(() => stream = v),
                        ),
                        const SizedBox(height: 4),
                        _CapabilityPicker(
                          title: '技能',
                          icon: Icons.auto_awesome_outlined,
                          selected: skillIds,
                          available: widget.chatController.skills,
                          onToggle: (id, on) => setModalState(() {
                            on ? skillIds.add(id) : skillIds.remove(id);
                          }),
                        ),
                        const SizedBox(height: 10),
                        _CapabilityPicker(
                          title: 'MCP 服务器',
                          icon: Icons.hub_outlined,
                          selected: mcpIds,
                          available: widget.chatController.mcpServers,
                          onToggle: (id, on) => setModalState(() {
                            on ? mcpIds.add(id) : mcpIds.remove(id);
                          }),
                        ),
                        const SizedBox(height: 10),
                        _CapabilityPicker(
                          title: '知识库',
                          icon: Icons.menu_book_outlined,
                          selected: knowledgeIds,
                          available: widget.chatController.knowledgeBases,
                          onToggle: (id, on) => setModalState(() {
                            on ? knowledgeIds.add(id) : knowledgeIds.remove(id);
                          }),
                        ),
                        const SizedBox(height: 10),
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        '预设对话',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '添加预设消息',
                                      iconSize: 19,
                                      onPressed: presetMessages.length >= 24
                                          ? null
                                          : () => setModalState(() =>
                                              presetMessages.add(
                                                  const AgentPresetMessage())),
                                      icon: const Icon(
                                          Icons.add_circle_outline_rounded),
                                    ),
                                  ],
                                ),
                                if (presetMessages.isEmpty)
                                  Text(
                                    '这些消息会在系统提示词之后、用户实际对话之前发送，不会保存到会话记录。',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.5,
                                      color: Colors.white
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                for (var i = 0;
                                    i < presetMessages.length;
                                    i++)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: _PresetMessageEditor(
                                      key: ValueKey('preset-$i'),
                                      message: presetMessages[i],
                                      onChanged: (next) => setModalState(() =>
                                          presetMessages[i] = next),
                                      onRemove: () => setModalState(
                                          () => presetMessages.removeAt(i)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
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

  Future<void> _confirmDelete(AgentItem agent) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除助理？'),
        content: Text('「${agent.name}」将被删除，引用它的会话会回退到默认助理。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.chatController.api.deleteAgent(agent.id);
      await _load();
      await widget.chatController.syncAll();
      if (mounted) showSettingsSnack(context, '助理已删除');
    } catch (e) {
      if (mounted) showSettingsSnack(context, '删除失败: $e');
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
                  if (_error != null) SettingsErrorCard(message: _error!),
                  if (_agents.isEmpty && !_loading)
                    const SettingsStateView(
                      icon: Icons.auto_awesome_outlined,
                      title: '暂无助理',
                      detail: '创建一个助理来固定角色设定、默认模型与可用的技能和知识库。',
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
                          child: Icon(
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
                            if (agent.skillIds.isNotEmpty ||
                                agent.mcpServerIds.isNotEmpty ||
                                agent.knowledgeBaseIds.isNotEmpty ||
                                agent.presetMessages.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (agent.skillIds.isNotEmpty)
                                      _MiniTag(
                                          '技能 ${agent.skillIds.length}'),
                                    if (agent.mcpServerIds.isNotEmpty)
                                      _MiniTag(
                                          'MCP ${agent.mcpServerIds.length}'),
                                    if (agent.knowledgeBaseIds.isNotEmpty)
                                      _MiniTag(
                                          '知识库 ${agent.knowledgeBaseIds.length}'),
                                    if (agent.presetMessages.isNotEmpty)
                                      _MiniTag(
                                          '预设 ${agent.presetMessages.length}'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            if (action == 'edit') {
                              await _showAgentEditor(agent);
                            } else if (action == 'delete') {
                              await _confirmDelete(agent);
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

class _MiniTag extends StatelessWidget {
  final String label;

  const _MiniTag(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          color: Colors.white.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

/// Multi-select over the resources the current instance exposes. The picker
/// keeps unknown saved IDs visible instead of silently dropping configuration
/// when a plugin that provides them is disabled.
class _CapabilityPicker extends StatelessWidget {
  final String title;
  final IconData icon;
  final Set<String> selected;
  final List<NamedResourceItem> available;
  final void Function(String id, bool on) onToggle;

  const _CapabilityPicker({
    required this.title,
    required this.icon,
    required this.selected,
    required this.available,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final known = {for (final item in available) item.id: item};
    final unknown = selected.where((id) => !known.containsKey(id)).toList();

    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(icon, size: 19),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        subtitle: Text(
          selected.isEmpty ? '未选择' : '已选 ${selected.length} 项',
          style: const TextStyle(fontSize: 11.5),
        ),
        childrenPadding: const EdgeInsets.only(bottom: 6),
        children: [
          if (available.isEmpty && unknown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Text(
                '当前实例没有可用的$title。',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
            ),
          for (final item in available)
            CheckboxListTile(
              dense: true,
              value: selected.contains(item.id),
              title: Text(
                item.name.isEmpty ? item.id : item.name,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: item.description.isEmpty
                  ? null
                  : Text(
                      item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
              onChanged: (v) => onToggle(item.id, v == true),
            ),
          for (final id in unknown)
            CheckboxListTile(
              dense: true,
              value: true,
              title: Text(id, style: const TextStyle(fontSize: 13)),
              subtitle: const Text(
                '当前实例未提供该资源',
                style: TextStyle(fontSize: 11),
              ),
              onChanged: (v) => onToggle(id, v == true),
            ),
        ],
      ),
    );
  }
}

class _PresetMessageEditor extends StatefulWidget {
  final AgentPresetMessage message;
  final ValueChanged<AgentPresetMessage> onChanged;
  final VoidCallback onRemove;

  const _PresetMessageEditor({
    super.key,
    required this.message,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_PresetMessageEditor> createState() => _PresetMessageEditorState();
}

class _PresetMessageEditorState extends State<_PresetMessageEditor> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.message.content);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DropdownButton<String>(
                value: widget.message.role,
                underline: const SizedBox.shrink(),
                style: const TextStyle(fontSize: 12.5),
                items: const [
                  DropdownMenuItem(value: 'system', child: Text('system')),
                  DropdownMenuItem(value: 'user', child: Text('user')),
                  DropdownMenuItem(
                      value: 'assistant', child: Text('assistant')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  widget.onChanged(
                    AgentPresetMessage(role: v, content: _ctrl.text),
                  );
                },
              ),
              const Spacer(),
              IconButton(
                tooltip: '移除',
                iconSize: 17,
                onPressed: widget.onRemove,
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
            ],
          ),
          TextField(
            controller: _ctrl,
            minLines: 1,
            maxLines: 4,
            style: const TextStyle(fontSize: 12.5),
            decoration: const InputDecoration(
              hintText: '消息内容',
              isDense: true,
            ),
            onChanged: (v) => widget.onChanged(
              AgentPresetMessage(role: widget.message.role, content: v),
            ),
          ),
        ],
      ),
    );
  }
}
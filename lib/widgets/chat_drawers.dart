import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/instance_state.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';

class LeftWorkspaceDrawer extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenWebUi;
  final VoidCallback onOpenInstanceMonitor;
  final VoidCallback onOpenTerminal;

  const LeftWorkspaceDrawer({
    super.key,
    required this.chatController,
    required this.instanceController,
    required this.onOpenSettings,
    required this.onOpenWebUi,
    required this.onOpenInstanceMonitor,
    required this.onOpenTerminal,
  });

  @override
  State<LeftWorkspaceDrawer> createState() => _LeftWorkspaceDrawerState();
}

class _LeftWorkspaceDrawerState extends State<LeftWorkspaceDrawer> {
  String _searchQuery = '';

  Future<void> _showCreateWorkspaceDialog() async {
    final nameCtrl = TextEditingController();
    final pathCtrl = TextEditingController(
      text: ChatController.defaultWorkspacePath,
    );
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建工作区'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: '工作区名称',
                hintText: '例如：我的项目',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pathCtrl,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'PRoot 目录路径',
                hintText: '/root/workspace',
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
            child: const Text('创建'),
          ),
        ],
      ),
    );
    if (created == true) {
      await widget.chatController.createWorkspace(nameCtrl.text, pathCtrl.text);
    }
    nameCtrl.dispose();
    pathCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 304,
      backgroundColor: const Color(0xFF0E1422),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.chatController,
            widget.instanceController,
          ]),
          builder: (context, _) {
            final chat = widget.chatController;
            final inst = widget.instanceController;
            final sessions = chat.filteredSessions.where((s) {
              if (_searchQuery.trim().isEmpty) return true;
              return s.title
                  .toLowerCase()
                  .contains(_searchQuery.trim().toLowerCase());
            }).toList();

            final statusColor = inst.httpHealthy
                ? AppTheme.successGreen
                : inst.serverStatus == ServerStatus.starting ||
                        inst.serverStatus == ServerStatus.running
                    ? AppTheme.warningAmber
                    : Colors.white38;

            return Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              AppTheme.primarySeed,
                              AppTheme.accentViolet
                            ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Veloce Lab Go',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    inst.isRemoteMode
                                        ? (inst.httpHealthy
                                            ? '远程实例 · 已连接'
                                            : '远程实例 · 未连接')
                                        : (inst.httpHealthy
                                            ? 'PRoot 运行中 :${inst.config.port}'
                                            : inst.serverStatus ==
                                                    ServerStatus.starting
                                                ? 'PRoot 启动中...'
                                                : 'PRoot 未运行'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.65),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '刷新数据',
                        iconSize: 20,
                        onPressed: chat.syncAll,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Workspaces Section
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                  child: Row(
                    children: [
                      Text(
                        '工作区',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '新建工作区',
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        onPressed: _showCreateWorkspaceDialog,
                        icon: const Icon(Icons.create_new_folder_outlined),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('全部', style: TextStyle(fontSize: 12)),
                          selected: chat.selectedWorkspaceId.isEmpty,
                          onSelected: (_) => chat.selectWorkspace(''),
                        ),
                      ),
                      for (final ws in chat.workspaces)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InputChip(
                            avatar: const Icon(Icons.folder_outlined, size: 15),
                            label: Text(
                              ws.name,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: chat.selectedWorkspaceId == ws.id,
                            onSelected: (_) => chat.selectWorkspace(ws.id),
                            onDeleted: ws.path ==
                                        ChatController.defaultWorkspacePath ||
                                    ws.id.isEmpty
                                ? null
                                : () => chat.deleteWorkspace(ws.id),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      chat.effectiveWorkspacePath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),

                const Divider(height: 1),

                // New Session + Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 38,
                          child: TextField(
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: const TextStyle(fontSize: 13),
                            decoration: const InputDecoration(
                              hintText: '搜索会话...',
                              prefixIcon: Icon(Icons.search_rounded, size: 18),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          await chat.createNewSession();
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(40, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Icon(Icons.add_rounded, size: 20),
                      ),
                    ],
                  ),
                ),

                // Sessions List
                Expanded(
                  child: sessions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              inst.httpHealthy
                                  ? '当前工作区暂无会话\n点击右上角 + 创建新对话'
                                  : '等待 PRoot 服务就绪后加载会话...',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          itemCount: sessions.length,
                          itemBuilder: (context, index) {
                            final s = sessions[index];
                            final selected = chat.activeSession?.id == s.id;
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.primarySeed
                                        .withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.only(
                                  left: 12,
                                  right: 4,
                                ),
                                leading: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 17,
                                  color: selected
                                      ? AppTheme.primarySeed
                                      : Colors.white60,
                                ),
                                title: Text(
                                  s.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                                subtitle: s.modelName.isNotEmpty
                                    ? Text(
                                        s.modelName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.white
                                              .withValues(alpha: 0.45),
                                        ),
                                      )
                                    : null,
                                trailing: PopupMenuButton<String>(
                                  iconSize: 18,
                                  onSelected: (action) {
                                    if (action == 'delete') {
                                      chat.deleteSession(s.id);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        '删除会话',
                                        style: TextStyle(
                                            color: AppTheme.dangerRed),
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  chat.selectSession(s.id);
                                },
                              ),
                            );
                          },
                        ),
                ),

                const Divider(height: 1),

                // Bottom fixed navigation buttons
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenWebUi();
                              },
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              icon: const Icon(Icons.language_rounded, size: 17),
                              label: const Text('Web 端',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenInstanceMonitor();
                              },
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              icon: const Icon(Icons.monitor_heart_outlined,
                                  size: 17),
                              label: const Text('实例状态',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenSettings();
                              },
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(42),
                              ),
                              icon: const Icon(Icons.settings_rounded, size: 19),
                              label: const Text('设置'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'PRoot 终端',
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenTerminal();
                            },
                            icon: const Icon(Icons.terminal_rounded, size: 20),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class RightSessionInfoDrawer extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenWebUi;

  const RightSessionInfoDrawer({
    super.key,
    required this.chatController,
    required this.instanceController,
    required this.onOpenTerminal,
    required this.onOpenWebUi,
  });

  @override
  State<RightSessionInfoDrawer> createState() => _RightSessionInfoDrawerState();
}

class _RightSessionInfoDrawerState extends State<RightSessionInfoDrawer> {
  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 312,
      backgroundColor: const Color(0xFF0E1422),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.chatController,
            widget.instanceController,
          ]),
          builder: (context, _) {
            final chat = widget.chatController;
            final inst = widget.instanceController;
            final session = chat.activeSession;
            final usage = chat.usage;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      '会话信息',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      iconSize: 20,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (session == null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        '当前尚未选中会话。发送第一条消息或点击「+」新建会话后，这里会显示详细的会话参数与 Token 用量。',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  )
                else ...[
                  // Session Overview
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  session.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '重命名会话',
                                iconSize: 17,
                                visualDensity: VisualDensity.compact,
                                onPressed: () async {
                                  final ctrl = TextEditingController(
                                      text: session.title);
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('重命名会话'),
                                      content: TextField(
                                        controller: ctrl,
                                        decoration: const InputDecoration(
                                            labelText: '会话标题'),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(false),
                                          child: const Text('取消'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(true),
                                          child: const Text('保存'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await chat.renameActiveSession(ctrl.text);
                                  }
                                  ctrl.dispose();
                                },
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'AI 重生成标题',
                                iconSize: 18,
                                visualDensity: VisualDensity.compact,
                                onPressed: chat.regenerateActiveTitle,
                                icon: const Icon(Icons.auto_awesome_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(
                                  ClipboardData(text: session.id));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已复制 Session ID')),
                              );
                            },
                            child: Text(
                              'ID: ${session.id}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.48),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _InfoPill(
                                label: '消息 ${session.messages.length}',
                                icon: Icons.forum_outlined,
                              ),
                              _InfoPill(
                                label: 'Token ${usage.totalTokens}',
                                icon: Icons.data_usage_rounded,
                              ),
                              if (usage.promptTokens > 0 ||
                                  usage.completionTokens > 0)
                                _InfoPill(
                                  label:
                                      '入 ${usage.promptTokens} / 出 ${usage.completionTokens}',
                                  icon: Icons.swap_vert_rounded,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Workspace Binding & Parameters
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '运行配置',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (chat.workspaces.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: chat.workspaces
                                      .any((w) => w.id == session.workspaceId)
                                  ? session.workspaceId
                                  : null,
                              decoration: const InputDecoration(
                                labelText: '绑定工作区',
                                isDense: true,
                              ),
                              items: chat.workspaces
                                  .map((w) => DropdownMenuItem(
                                        value: w.id,
                                        child: Text(
                                          '${w.name} (${w.path})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (wsId) {
                                if (wsId != null && wsId.isNotEmpty) {
                                  chat.bindActiveSessionWorkspace(wsId);
                                }
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (chat.devices.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: chat.devices.any(
                                      (d) => d.id == chat.effectiveDeviceId)
                                  ? chat.effectiveDeviceId
                                  : null,
                              decoration: const InputDecoration(
                                labelText: '执行设备 (Connector)',
                                isDense: true,
                              ),
                              items: chat.devices
                                  .map((d) => DropdownMenuItem(
                                        value: d.id,
                                        child: Text(
                                          '${d.name} (${d.online ? "在线" : "离线"})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (deviceId) {
                                if (deviceId != null) {
                                  chat.updateActiveSessionSettings(
                                    session.copyWith(
                                        connectorDeviceId: deviceId),
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                          DropdownButtonFormField<String>(
                            initialValue:
                                ['assistant', 'chat'].contains(session.runMode)
                                    ? session.runMode
                                    : 'assistant',
                            decoration: const InputDecoration(
                              labelText: '会话模式',
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'assistant',
                                  child: Text('助理模式（启用工具调用）')),
                              DropdownMenuItem(
                                  value: 'chat', child: Text('纯对话模式')),
                            ],
                            onChanged: (mode) {
                              if (mode != null) {
                                chat.updateActiveSessionSettings(
                                  session.copyWith(runMode: mode),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          if (chat.agents.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: chat.agents
                                      .any((a) => a.id == session.agentId)
                                  ? session.agentId
                                  : '',
                              decoration: const InputDecoration(
                                labelText: '助手 (Agent)',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('默认助手'),
                                ),
                                ...chat.agents.map((a) => DropdownMenuItem(
                                      value: a.id,
                                      child: Text(a.name),
                                    )),
                              ],
                              onChanged: (agentId) {
                                if (agentId != null) {
                                  chat.updateActiveSessionSettings(
                                    session.copyWith(agentId: agentId),
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                          DropdownButtonFormField<String>(
                            initialValue: const ['', 'low', 'medium', 'high']
                                    .contains(session.reasoningEffort)
                                ? session.reasoningEffort
                                : '',
                            decoration: const InputDecoration(
                              labelText: '推理强度 (Reasoning Effort)',
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('默认')),
                              DropdownMenuItem(value: 'low', child: Text('低 (Low)')),
                              DropdownMenuItem(
                                  value: 'medium', child: Text('中 (Medium)')),
                              DropdownMenuItem(
                                  value: 'high', child: Text('高 (High)')),
                            ],
                            onChanged: (effort) {
                              if (effort != null) {
                                chat.updateActiveSessionSettings(
                                  session.copyWith(reasoningEffort: effort),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: const [
                              'sandbox',
                              'assistant',
                              'full_access'
                            ].contains(session.connectorApprovalMode)
                                ? session.connectorApprovalMode
                                : 'sandbox',
                            decoration: const InputDecoration(
                              labelText: '工具权限审批策略',
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'sandbox',
                                  child: Text('沙箱模式（工作区内自动执行）')),
                              DropdownMenuItem(
                                  value: 'assistant', child: Text('每次执行均需审批')),
                              DropdownMenuItem(
                                  value: 'full_access',
                                  child: Text('完全自动允许 (Full Access)')),
                            ],
                            onChanged: (mode) {
                              if (mode != null) {
                                chat.updateActiveSessionSettings(
                                  session.copyWith(
                                    connectorApprovalMode: mode,
                                    connectorAutoApprove: mode == 'full_access',
                                  ),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Text('Temperature',
                                  style: TextStyle(fontSize: 12.5)),
                              const Spacer(),
                              Text(
                                session.temperature == null
                                    ? '默认'
                                    : session.temperature!.toStringAsFixed(2),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: (session.temperature ?? 0.7).clamp(0.0, 2.0),
                            min: 0.0,
                            max: 2.0,
                            divisions: 20,
                            onChanged: (val) {
                              chat.updateActiveSessionSettings(
                                session.copyWith(temperature: val),
                              );
                            },
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('自动压缩上下文'),
                            value: session.autoCompressContext,
                            onChanged: (v) {
                              chat.updateActiveSessionSettings(
                                session.copyWith(autoCompressContext: v),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (chat.skills.isNotEmpty ||
                      chat.mcpServers.isNotEmpty ||
                      chat.knowledgeBases.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '能力挂载 (Skills / MCP / 知识库)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (chat.skills.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text('Skills',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.6))),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: chat.skills.map((s) {
                                  final active =
                                      session.skillIds.contains(s.id);
                                  return FilterChip(
                                    label: Text(s.name,
                                        style: const TextStyle(fontSize: 11.5)),
                                    selected: active,
                                    onSelected: (v) {
                                      final next =
                                          List<String>.from(session.skillIds);
                                      if (v) {
                                        if (!next.contains(s.id)) {
                                          next.add(s.id);
                                        }
                                      } else {
                                        next.remove(s.id);
                                      }
                                      chat.updateActiveSessionSettings(
                                        session.copyWith(skillIds: next),
                                      );
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                            if (chat.mcpServers.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text('MCP 服务器',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.6))),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: chat.mcpServers.map((m) {
                                  final active =
                                      session.mcpServerIds.contains(m.id);
                                  return FilterChip(
                                    label: Text(m.name,
                                        style: const TextStyle(fontSize: 11.5)),
                                    selected: active,
                                    onSelected: (v) {
                                      final next = List<String>.from(
                                          session.mcpServerIds);
                                      if (v) {
                                        if (!next.contains(m.id)) {
                                          next.add(m.id);
                                        }
                                      } else {
                                        next.remove(m.id);
                                      }
                                      chat.updateActiveSessionSettings(
                                        session.copyWith(mcpServerIds: next),
                                      );
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                            if (chat.knowledgeBases.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text('知识库',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.6))),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: chat.knowledgeBases.map((kb) {
                                  final active =
                                      session.knowledgeBaseIds.contains(kb.id);
                                  return FilterChip(
                                    label: Text(kb.name,
                                        style: const TextStyle(fontSize: 11.5)),
                                    selected: active,
                                    onSelected: (v) {
                                      final next = List<String>.from(
                                          session.knowledgeBaseIds);
                                      if (v) {
                                        if (!next.contains(kb.id)) {
                                          next.add(kb.id);
                                        }
                                      } else {
                                        next.remove(kb.id);
                                      }
                                      chat.updateActiveSessionSettings(
                                        session.copyWith(
                                            knowledgeBaseIds: next),
                                      );
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Session Operations
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.compress_rounded, size: 19),
                          title: const Text('立即压缩上下文 (Compact)'),
                          onTap: () async {
                            final ok = await chat.compactActiveSession();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text(ok ? '上下文已压缩' : '压缩失败或消息过少'),
                                ),
                              );
                            }
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.cleaning_services_outlined,
                              size: 19),
                          title: const Text('清空当前会话消息'),
                          onTap: () async {
                            await chat.clearActiveSessionMessages();
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.delete_outline_rounded,
                              size: 19, color: AppTheme.dangerRed),
                          title: const Text(
                            '删除此会话',
                            style: TextStyle(color: AppTheme.dangerRed),
                          ),
                          onTap: () async {
                            await chat.deleteSession(session.id);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // PRoot Local Backend Status Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: inst.httpHealthy
                                    ? AppTheme.successGreen
                                    : inst.serverStatus == ServerStatus.starting
                                        ? AppTheme.warningAmber
                                        : Colors.white38,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              '本地 PRoot 实例',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              inst.serverStatus == ServerStatus.running
                                  ? formatDuration(inst.uptime)
                                  : inst.serverStatus.name,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              avatar: Icon(
                                inst.serverStatus == ServerStatus.running
                                    ? Icons.restart_alt_rounded
                                    : Icons.play_arrow_rounded,
                                size: 16,
                              ),
                              label: Text(
                                inst.serverStatus == ServerStatus.running
                                    ? '重启'
                                    : '启动',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () {
                                if (inst.serverStatus == ServerStatus.running) {
                                  inst.restartServer();
                                } else {
                                  inst.startServer();
                                }
                              },
                            ),
                            ActionChip(
                              avatar:
                                  const Icon(Icons.terminal_rounded, size: 16),
                              label: const Text('终端',
                                  style: TextStyle(fontSize: 12)),
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenTerminal();
                              },
                            ),
                            ActionChip(
                              avatar:
                                  const Icon(Icons.language_rounded, size: 16),
                              label: const Text('Web 端',
                                  style: TextStyle(fontSize: 12)),
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenWebUi();
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final String label;
  final IconData icon;

  const _InfoPill({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11.5)),
        ],
      ),
    );
  }
}

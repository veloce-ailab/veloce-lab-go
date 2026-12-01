import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../models/instance_state.dart';
import '../screens/modules/community_screen.dart';
import '../screens/modules/file_library_screen.dart';
import '../screens/modules/image_studio_screen.dart';
import '../screens/modules/knowledge_screen.dart';
import '../screens/modules/mcp_screen.dart';
import '../screens/modules/memory_screen.dart';
import '../screens/modules/scheduler_delivery_screen.dart';
import '../screens/modules/skills_screen.dart';
import '../screens/workspace_tools/quota_monitor_screen.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';
import 'tap_scale.dart';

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
  String _statusFilter = 'all'; // 'all' | 'running' | 'pending'
  bool _showWorkspaceStrip = false;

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
                labelText: '目录路径',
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

  Future<void> _showRenameDialog(ChatSessionItem session) async {
    final ctrl = TextEditingController(text: session.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名对话'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '对话标题'),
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
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await widget.chatController.renameSession(session.id, ctrl.text);
    }
    ctrl.dispose();
  }

  Future<void> _showSortSheet() async {
    final current = widget.chatController.sortMode;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1F2E),
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '会话排序方式',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            for (final item in const [
              (SessionSortMode.updatedDesc, Icons.schedule_rounded, '按最近更新'),
              (SessionSortMode.createdDesc, Icons.add_circle_outline_rounded, '按最近创建'),
              (SessionSortMode.titleAsc, Icons.sort_by_alpha_rounded, '按标题名称 (A-Z)'),
            ])
              ListTile(
                leading: Icon(
                  item.$2,
                  color: current == item.$1 ? AppTheme.primarySeed : null,
                ),
                title: Text(item.$3),
                trailing: current == item.$1
                    ? Icon(Icons.check_rounded,
                        color: AppTheme.primarySeed)
                    : null,
                onTap: () {
                  widget.chatController.setSortMode(item.$1);
                  Navigator.of(ctx).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showWorkspacePickerSheet() async {
    final chat = widget.chatController;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1F2E),
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  const Text(
                    '切换工作区',
                    style:
                        TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _showCreateWorkspaceDialog();
                    },
                    icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                    label: const Text('新建'),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('全部对话'),
              subtitle: const Text('显示所有工作区的会话'),
              trailing: chat.selectedWorkspaceId.isEmpty
                  ? Icon(Icons.check_rounded, color: AppTheme.primarySeed)
                  : null,
              onTap: () {
                chat.selectWorkspace('');
                Navigator.of(ctx).pop();
              },
            ),
            for (final ws in chat.workspaces)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(ws.name),
                subtitle: Text(
                  ws.path,
                  style:
                      const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (chat.selectedWorkspaceId == ws.id)
                      Icon(Icons.check_rounded,
                          color: AppTheme.primarySeed),
                    if (ws.path != ChatController.defaultWorkspacePath &&
                        ws.id.isNotEmpty)
                      IconButton(
                        iconSize: 18,
                        onPressed: () {
                          chat.deleteWorkspace(ws.id);
                          Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppTheme.dangerRed),
                      ),
                  ],
                ),
                onTap: () {
                  chat.selectWorkspace(ws.id);
                  Navigator.of(ctx).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showQuickAppsSheet() async {
    void openPage(BuildContext ctx, Widget page) {
      Navigator.of(ctx).pop();
      Navigator.of(context).pop();
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1F2E),
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                '工作台模块',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: Icon(Icons.menu_book_outlined, color: AppTheme.primarySeed),
              title: const Text('知识库'),
              subtitle: const Text('知识库与文档管理、向量化检索'),
              onTap: () => openPage(
                  ctx, KnowledgeScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.auto_fix_high_rounded,
                  color: AppTheme.accentViolet),
              title: const Text('技能管理'),
              subtitle: const Text('编辑 SKILL.md 与安装技能包'),
              onTap: () => openPage(
                  ctx, SkillsScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.cable_rounded, color: Color(0xFF38BDF8)),
              title: const Text('MCP 服务器'),
              subtitle: const Text('配置用户级 MCP 服务连接'),
              onTap: () => openPage(
                  ctx, McpServersScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.psychology_outlined,
                  color: Color(0xFFF472B6)),
              title: const Text('长期记忆'),
              subtitle: const Text('查看与编辑全局/助理记忆'),
              onTap: () => openPage(
                  ctx, MemoryScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.folder_copy_outlined,
                  color: AppTheme.warningAmber),
              title: const Text('文件库'),
              subtitle: const Text('上传、预览、编辑与管理个人文件'),
              onTap: () => openPage(
                  ctx, FileLibraryScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined, color: Color(0xFFFB923C)),
              title: const Text('图片生成工作室'),
              subtitle: const Text('文生图、参考图生成与作品画廊'),
              onTap: () => openPage(
                  ctx, ImageStudioScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.schedule_send_outlined,
                  color: AppTheme.successGreen),
              title: const Text('定时任务 & 结果投递'),
              subtitle: const Text('配置定时 AI 任务与 Webhook/Email 投递'),
              onTap: () => openPage(
                ctx,
                SchedulerAndDeliveryScreen(chatController: widget.chatController),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.explore_outlined, color: Color(0xFF60A5FA)),
              title: const Text('社区'),
              subtitle: const Text('浏览并导入社区角色、知识库与技能'),
              onTap: () => openPage(
                  ctx, CommunityScreen(chatController: widget.chatController)),
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined,
                  color: AppTheme.successGreen),
              title: const Text('上游配额监控'),
              subtitle: const Text('查看各上游模型渠道余额与配额'),
              onTap: () => openPage(
                ctx,
                QuotaMonitorScreen(chatController: widget.chatController),
              ),
            ),
            const Divider(height: 16),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                '系统与调试入口',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            ListTile(
              leading: Icon(Icons.language_rounded,
                  color: AppTheme.primarySeed),
              title: const Text('Web 端完整工作台'),
              subtitle: const Text('访问所有外部挂载的 Web 插件与完整管理面板'),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
                widget.onOpenWebUi();
              },
            ),
            ListTile(
              leading: const Icon(Icons.terminal_rounded,
                  color: AppTheme.successGreen),
              title: const Text('PRoot 控制台与日志'),
              subtitle: const Text('查看后端实时日志或执行 Linux 命令'),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
                widget.onOpenTerminal();
              },
            ),
            ListTile(
              leading: const Icon(Icons.monitor_heart_outlined,
                  color: AppTheme.accentViolet),
              title: const Text('实例运行监控'),
              subtitle: const Text('查看本地 PRoot 状态、启停/重启与更新'),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
                widget.onOpenInstanceMonitor();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _dateGroupLabel(String isoDate) {
    final dt = DateTime.tryParse(isoDate)?.toLocal();
    if (dt == null) return '更早';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff <= 0) return '今天';
    if (diff == 1) return '昨天';
    return '更早';
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 320,
      backgroundColor: const Color(0xFF171B26),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.chatController,
            widget.instanceController,
          ]),
          builder: (context, _) {
            final chat = widget.chatController;
            final inst = widget.instanceController;

            final rawSessions = chat.filteredSessions.where((s) {
              if (_searchQuery.trim().isNotEmpty &&
                  !s.title
                      .toLowerCase()
                      .contains(_searchQuery.trim().toLowerCase())) {
                return false;
              }
              if (_statusFilter == 'running') {
                return s.hasRunningBackendRun ||
                    (chat.activeSession?.id == s.id && chat.isStreaming);
              }
              if (_statusFilter == 'pending') {
                return chat.hasPendingApprovalFor(s);
              }
              return true;
            }).toList();

            // Group sessions by date (今天 / 昨天 / 更早) when sorted by time
            final grouped = <String, List<ChatSessionItem>>{};
            if (chat.sortMode == SessionSortMode.titleAsc) {
              grouped['按名称排序'] = rawSessions;
            } else {
              for (final s in rawSessions) {
                final ts = chat.sortMode == SessionSortMode.createdDesc
                    ? s.createdAt
                    : (s.updatedAt.isNotEmpty ? s.updatedAt : s.createdAt);
                final label = _dateGroupLabel(ts);
                grouped.putIfAbsent(label, () => []).add(s);
              }
            }

            final statusColor = inst.httpHealthy
                ? AppTheme.successGreen
                : (inst.serverStatus == ServerStatus.starting ||
                        inst.serverStatus == ServerStatus.running)
                    ? AppTheme.warningAmber
                    : Colors.white38;

            final wsLabel = chat.selectedWorkspace?.name ?? '全部对话';

            return Column(
              children: [
                // Top Brand + Action Buttons + New Chat Pill (matching reference screenshot)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFF93A5FF),
                              AppTheme.primarySeed,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Veloce',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const Spacer(),
                      _SidebarCircleIcon(
                        tooltip: '展开工作区列表',
                        icon: Icons.layers_outlined,
                        active: _showWorkspaceStrip,
                        onTap: () => setState(
                            () => _showWorkspaceStrip = !_showWorkspaceStrip),
                      ),
                      const SizedBox(width: 8),
                      _SidebarCircleIcon(
                        tooltip: '会话排序方式',
                        icon: Icons.swap_vert_rounded,
                        onTap: _showSortSheet,
                      ),
                      const SizedBox(width: 8),
                      TapScale(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () async {
                          await chat.createNewSession();
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA7B5F8),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_square,
                                  size: 15, color: Color(0xFF15192B)),
                              SizedBox(width: 5),
                              Text(
                                '新对话',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF15192B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Rounded Search Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.pillSurface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: '搜索对话',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.42),
                          fontSize: 13.5,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: Colors.white.withValues(alpha: 0.48),
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                ),

                // Optional expanded Workspace Chips Strip
                if (_showWorkspaceStrip)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '工作区 · ${chat.effectiveWorkspacePath}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.48),
                              ),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: _showCreateWorkspaceDialog,
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.create_new_folder_outlined,
                                    size: 16),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 34,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              _FilterPill(
                                label: '全部',
                                selected: chat.selectedWorkspaceId.isEmpty,
                                onTap: () => chat.selectWorkspace(''),
                              ),
                              for (final ws in chat.workspaces)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: _FilterPill(
                                    label: ws.name,
                                    selected: chat.selectedWorkspaceId == ws.id,
                                    onTap: () => chat.selectWorkspace(ws.id),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                // Workspace / All Conversations Row + Overflow menu
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
                  child: Row(
                    children: [
                      TapScale(
                        borderRadius: BorderRadius.circular(8),
                        scaleDown: 0.96,
                        onTap: _showWorkspacePickerSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 16,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                wsLabel,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      PressScaleWrapper(
                        child: IconButton(
                          tooltip: '排序与工作区操作',
                          iconSize: 19,
                          visualDensity: VisualDensity.compact,
                          onPressed: _showSortSheet,
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Status Filter Pills (全部 / 运行中 / 待确认 / 已归档)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Row(
                    children: [
                      _FilterPill(
                        label: '全部',
                        selected: !chat.showArchived && _statusFilter == 'all',
                        onTap: () {
                          chat.setShowArchived(false);
                          setState(() => _statusFilter = 'all');
                        },
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: '运行中',
                        selected:
                            !chat.showArchived && _statusFilter == 'running',
                        onTap: () {
                          chat.setShowArchived(false);
                          setState(() => _statusFilter = 'running');
                        },
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: '待确认',
                        selected:
                            !chat.showArchived && _statusFilter == 'pending',
                        onTap: () {
                          chat.setShowArchived(false);
                          setState(() => _statusFilter = 'pending');
                        },
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: '已归档',
                        selected: chat.showArchived,
                        onTap: () {
                          chat.setShowArchived(true);
                          setState(() => _statusFilter = 'all');
                        },
                      ),
                    ],
                  ),
                ),

                // Date-Grouped Sessions List
                Expanded(
                  child: rawSessions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              inst.httpHealthy
                                  ? '暂无匹配的对话\n点击右上角「新对话」开始'
                                  : '等待实例连接后加载对话...',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.42),
                              ),
                            ),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                          children: [
                            for (final entry in grouped.entries) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(8, 10, 8, 6),
                                child: Text(
                                  entry.key,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.42),
                                  ),
                                ),
                              ),
                              for (final s in entry.value)
                                _SessionRow(
                                  session: s,
                                  selected: chat.activeSession?.id == s.id,
                                  running: s.hasRunningBackendRun ||
                                      (chat.activeSession?.id == s.id &&
                                          chat.isStreaming),
                                  pinned: chat.isPinned(s.id),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    chat.selectSession(s.id);
                                  },
                                  onRename: () => _showRenameDialog(s),
                                  onRegenerateTitle: () =>
                                      chat.regenerateSessionTitle(s.id),
                                  onTogglePin: () => chat.togglePinSession(s.id),
                                  onToggleArchive: () =>
                                      chat.archiveSession(s.id, !s.archived),
                                  onDelete: () => chat.deleteSession(s.id),
                                ),
                            ],
                          ],
                        ),
                ),

                // Bottom Bar (matching reference screenshot: [📱 本机 · 运行中 ⇅]   [⠿] [⚙])
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TapScale(
                          borderRadius: BorderRadius.circular(14),
                          scaleDown: 0.97,
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onOpenInstanceMonitor();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 2, vertical: 2),
                            child: Row(
                              children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: AppTheme.pillSurface,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color:
                                        Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Icon(
                                  inst.isRemoteMode
                                      ? Icons.cloud_outlined
                                      : Icons.smartphone_rounded,
                                  size: 18,
                                  color: const Color(0xFFD0D6E6),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      inst.isRemoteMode ? '远程' : '本机',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Container(
                                          width: 6.5,
                                          height: 6.5,
                                          decoration: BoxDecoration(
                                            color: statusColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          inst.httpHealthy
                                              ? '运行中'
                                              : (inst.serverStatus ==
                                                      ServerStatus.starting
                                                  ? '启动中'
                                                  : '未运行'),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.white
                                                .withValues(alpha: 0.58),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.unfold_more_rounded,
                                size: 18,
                                color: Colors.white.withValues(alpha: 0.45),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(width: 10),
                      _SidebarCircleIcon(
                        tooltip: 'Web 端工作台 / 终端',
                        icon: Icons.apps_rounded,
                        size: 40,
                        onTap: _showQuickAppsSheet,
                      ),
                      const SizedBox(width: 10),
                      _SidebarCircleIcon(
                        tooltip: '设置',
                        icon: Icons.settings_outlined,
                        size: 40,
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onOpenSettings();
                        },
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

class _SidebarCircleIcon extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final double size;

  const _SidebarCircleIcon({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: TapScale(
        borderRadius: BorderRadius.circular(size / 2),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: active
                ? AppTheme.primarySeed.withValues(alpha: 0.25)
                : AppTheme.pillSurface,
            shape: BoxShape.circle,
            border: Border.all(
              color: active
                  ? AppTheme.primarySeed.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Icon(
            icon,
            size: size * 0.48,
            color: active ? AppTheme.primarySeed : const Color(0xFFD5DBE8),
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFEAEEF8)
              : AppTheme.pillSurface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            color: selected
                ? const Color(0xFF15192B)
                : Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final ChatSessionItem session;
  final bool selected;
  final bool running;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onRegenerateTitle;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;

  const _SessionRow({
    required this.session,
    required this.selected,
    required this.running,
    required this.pinned,
    required this.onTap,
    required this.onRename,
    required this.onRegenerateTitle,
    required this.onTogglePin,
    required this.onToggleArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: selected
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TapScale(
        borderRadius: BorderRadius.circular(12),
        scaleDown: 0.98,
        onTap: onTap,
        onLongPress: onRename,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 2, top: 4, bottom: 4),
          child: Row(
            children: [
              if (pinned) ...[
                Icon(Icons.push_pin_rounded,
                    size: 13, color: AppTheme.primarySeed),
                const SizedBox(width: 6),
              ],
              if (running) ...[
                const SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.6),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  session.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    color: selected
                        ? Colors.white
                        : const Color(0xFFD6DCE9),
                  ),
                ),
              ),
              PressScaleWrapper(
                child: PopupMenuButton<String>(
                  iconSize: 17,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                  onSelected: (action) {
                    if (action == 'rename') {
                      onRename();
                    } else if (action == 'regen') {
                      onRegenerateTitle();
                    } else if (action == 'pin') {
                      onTogglePin();
                    } else if (action == 'archive') {
                      onToggleArchive();
                    } else if (action == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'pin',
                      child: Text(pinned ? '取消置顶' : '置顶对话'),
                    ),
                    const PopupMenuItem(value: 'rename', child: Text('重命名')),
                    const PopupMenuItem(
                        value: 'regen', child: Text('AI 重生成标题')),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(session.archived ? '取消归档' : '归档对话'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        '删除对话',
                        style: TextStyle(color: AppTheme.dangerRed),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

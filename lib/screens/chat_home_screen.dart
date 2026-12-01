import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';

import '../models/chat_models.dart';
import '../models/instance_state.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../services/session_terminal_controller.dart';
import '../services/veloce_api_client.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_drawers.dart';
import '../widgets/chat_enhancements.dart';
import '../widgets/operation_timeline.dart';
import '../widgets/tap_scale.dart';
import 'modules/community_screen.dart';
import 'modules/file_library_screen.dart';
import 'modules/image_studio_screen.dart';
import 'modules/knowledge_screen.dart';
import 'modules/mcp_screen.dart';
import 'modules/memory_screen.dart';
import 'modules/scheduler_delivery_screen.dart';
import 'modules/skills_screen.dart';
import 'workspace_tools/explorer_screen.dart';
import 'workspace_tools/git_screen.dart';
import 'workspace_tools/quota_monitor_screen.dart';
import 'workspace_tools/remote_terminal_screen.dart';
import 'workspace_tools/side_ask_screen.dart';
import 'workspace_tools/timeline_screen.dart';

class ChatHomeScreen extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;
  final SessionTerminalController sessionTerminalController;
  final VoidCallback onOpenWebUi;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenInstanceMonitor;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenSessionTerminal;

  const ChatHomeScreen({
    super.key,
    required this.chatController,
    required this.instanceController,
    required this.sessionTerminalController,
    required this.onOpenWebUi,
    required this.onOpenSettings,
    required this.onOpenInstanceMonitor,
    required this.onOpenTerminal,
    required this.onOpenSessionTerminal,
  });

  @override
  State<ChatHomeScreen> createState() => _ChatHomeScreenState();
}

class _ChatHomeScreenState extends State<ChatHomeScreen>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  bool _stickToBottom = true;
  bool _showScrollToBottomFab = false;
  bool _composerTrayOpen = false;
  String? _lastSessionId;
  int _lastRenderedSignature = 0;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollCtrl.addListener(_onScroll);
    _inputCtrl.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollCtrl.removeListener(_onScroll);
    _inputCtrl.removeListener(_onInputChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSlashCommand(String cmd) async {
    _inputCtrl.clear();
    final chat = widget.chatController;
    if (cmd == '/file') {
      await _pickAndAttachFile();
    } else if (cmd == '/files') {
      final picked = await Navigator.of(context).push<UploadedFileItem>(
        MaterialPageRoute(
          builder: (_) => FileLibraryScreen(
            chatController: chat,
            pickMode: true,
          ),
        ),
      );
      if (picked != null) {
        chat.attachUploadedFile(picked);
      }
    } else if (cmd == '/compact') {
      final ok = await chat.compactActiveSession();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? '上下文已压缩' : '压缩失败或消息过少')),
        );
      }
    } else if (cmd == '/plan') {
      await chat.toggleRuntypePlanMode();
    } else if (cmd == '/goal') {
      final ctrl = TextEditingController(text: chat.runtypeState.goal);
      final res = await showDialog<String?>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('设置长期目标 (/goal)'),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(hintText: '输入目标，留空清除'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (res != null) {
        await chat.setRuntypeGoal(res);
      }
    }
  }

  void _openCommandPalette() {
    final chat = widget.chatController;
    void push(Widget page) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }

    showCommandPaletteDialog(
      context,
      sessions: chat.sessions,
      onSelectSession: (id) => chat.selectSession(id),
      actions: [
        PaletteAction(
          id: 'new_chat',
          title: '新建对话',
          icon: Icons.edit_square,
          onRun: () => chat.startNewChatDraft(),
        ),
        PaletteAction(
          id: 'explorer',
          title: '工作区文件浏览 & 生成文件',
          subtitle: 'Explorer / Chat Files',
          icon: Icons.folder_outlined,
          onRun: () => push(ExplorerScreen(
            chatController: chat,
            onInsertPathToChat: (p) {
              _inputCtrl.text =
                  '${_inputCtrl.text}${_inputCtrl.text.isEmpty ? "" : " "}$p';
            },
          )),
        ),
        PaletteAction(
          id: 'git',
          title: 'Git 源代码管理',
          subtitle: '状态、Diff、提交、分支、同步',
          icon: Icons.call_split_rounded,
          onRun: () => push(GitScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'side_ask',
          title: '侧边快问 (Side-Ask)',
          icon: Icons.question_answer_outlined,
          onRun: () => push(SideAskScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'timeline',
          title: '执行时间线',
          icon: Icons.timeline_rounded,
          onRun: () => push(TimelineScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'remote_term',
          title: '远端设备终端 & SSH',
          icon: Icons.terminal_rounded,
          onRun: () => push(RemoteTerminalAndSshScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'tasks',
          title: '会话任务计划',
          icon: Icons.checklist_rounded,
          onRun: () => showSessionTasksSheet(context, chat),
        ),
        PaletteAction(
          id: 'knowledge',
          title: '知识库管理',
          icon: Icons.menu_book_outlined,
          onRun: () => push(KnowledgeScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'skills',
          title: '技能管理',
          icon: Icons.auto_fix_high_rounded,
          onRun: () => push(SkillsScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'mcp',
          title: 'MCP 服务器',
          icon: Icons.cable_rounded,
          onRun: () => push(McpServersScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'memory',
          title: '长期记忆',
          icon: Icons.psychology_outlined,
          onRun: () => push(MemoryScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'files',
          title: '个人文件库',
          icon: Icons.folder_copy_outlined,
          onRun: () => push(FileLibraryScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'images',
          title: '图片生成工作室',
          icon: Icons.image_outlined,
          onRun: () => push(ImageStudioScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'scheduler',
          title: '定时任务 & 结果投递',
          icon: Icons.schedule_send_outlined,
          onRun: () => push(SchedulerAndDeliveryScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'community',
          title: '社区',
          icon: Icons.explore_outlined,
          onRun: () => push(CommunityScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'quota',
          title: '上游渠道配额监控',
          icon: Icons.account_balance_wallet_outlined,
          onRun: () => push(QuotaMonitorScreen(chatController: chat)),
        ),
        PaletteAction(
          id: 'settings',
          title: '打开设置',
          icon: Icons.settings_outlined,
          onRun: widget.onOpenSettings,
        ),
      ],
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.instanceController.httpHealthy) {
      widget.chatController.refreshActiveSession();
    }
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final maxExtent = _scrollCtrl.position.maxScrollExtent;
    final distanceFromBottom = maxExtent - _scrollCtrl.offset;
    final nearBottom = distanceFromBottom <= 100;
    if (nearBottom != _stickToBottom) {
      _stickToBottom = nearBottom;
    }
    final shouldShowFab = distanceFromBottom > 180;
    if (shouldShowFab != _showScrollToBottomFab && mounted) {
      setState(() => _showScrollToBottomFab = shouldShowFab);
    }
  }

  void _scrollToBottom({bool force = false, bool jump = false}) {
    if (!force && !_stickToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      if (_showScrollToBottomFab && mounted) {
        setState(() => _showScrollToBottomFab = false);
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    setState(() => _composerTrayOpen = false);
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 88,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      final name = picked.name.isNotEmpty
          ? picked.name
          : 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ok = await widget.chatController.attachFile(
        name: name,
        bytes: bytes,
        mimeType: _guessMimeType(name),
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.chatController.errorMessage ?? '图片上传失败'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取图片失败: $e')),
        );
      }
    }
  }

  Future<void> _pickAndAttachFile() async {
    setState(() => _composerTrayOpen = false);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.first;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('无法读取所选文件内容')),
          );
        }
        return;
      }
      final mime = _guessMimeType(picked.name);
      final ok = await widget.chatController.attachFile(
        name: picked.name,
        bytes: bytes,
        mimeType: mime,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.chatController.errorMessage ?? '文件上传失败'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选择文件失败: $e')),
        );
      }
    }
  }

  String _guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.json')) return 'application/json';
    if (lower.endsWith('.md')) return 'text/markdown';
    if (lower.endsWith('.txt') ||
        lower.endsWith('.log') ||
        lower.endsWith('.dart') ||
        lower.endsWith('.ts') ||
        lower.endsWith('.tsx') ||
        lower.endsWith('.js') ||
        lower.endsWith('.py') ||
        lower.endsWith('.sh') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.yml')) {
      return 'text/plain';
    }
    return 'application/octet-stream';
  }

  Future<void> _showChannelPicker() async {
    final catalog = widget.chatController.catalog;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: const Color(0xFF1A1F2E),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '切换渠道 (Channel)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      widget.onOpenSettings();
                    },
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('管理渠道'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (catalog.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      '暂无可用渠道。请前往「设置 → 渠道与模型」添加上游渠道并同步模型。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: catalog.length,
                    itemBuilder: (_, idx) {
                      final ch = catalog[idx];
                      final selected =
                          widget.chatController.selectedChannelId == ch.id;
                      return ListTile(
                        leading: Icon(
                          selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: selected ? AppTheme.primarySeed : null,
                        ),
                        title: Text(ch.name),
                        subtitle: Text('${ch.models.length} 个可用模型'),
                        onTap: () {
                          widget.chatController
                              .setChannelAndModel(channelId: ch.id);
                          Navigator.of(ctx).pop();
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showModelPicker() async {
    final models = widget.chatController.availableModelsForSelectedChannel;
    String query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF1A1F2E),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = models
                .where((m) => m.toLowerCase().contains(query.toLowerCase()))
                .toList();
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.65,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '切换模型 (Model)',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _showChannelPicker();
                          },
                          icon: const Icon(Icons.hub_outlined, size: 15),
                          label: Text(
                            widget.chatController.selectedChannel?.name ??
                                '切换渠道',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      decoration: const InputDecoration(
                        hintText: '搜索模型名称...',
                        prefixIcon: Icon(Icons.search_rounded, size: 19),
                        isDense: true,
                      ),
                      onChanged: (v) => setModalState(() => query = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                models.isEmpty
                                    ? '当前渠道下暂无启用模型，请前往设置页添加或同步'
                                    : '未找到匹配的模型',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, idx) {
                                final m = filtered[idx];
                                final selected =
                                    widget.chatController.selectedModel == m;
                                return ListTile(
                                  dense: true,
                                  leading: Icon(
                                    selected
                                        ? Icons.check_circle_rounded
                                        : Icons.smart_toy_outlined,
                                    color:
                                        selected ? AppTheme.primarySeed : null,
                                  ),
                                  title: Text(
                                    m,
                                    style: TextStyle(
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  onTap: () {
                                    widget.chatController
                                        .setChannelAndModel(model: m);
                                    Navigator.of(ctx).pop();
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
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
              final success = await widget.chatController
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
    if (ok == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.chatController.errorMessage ?? '登录失败，请检查用户名或密码',
          ),
        ),
      );
    }
  }

  Future<void> _send([String? overrideText]) async {
    final text = overrideText ?? _inputCtrl.text;
    if (text.trim().isEmpty &&
        widget.chatController.pendingAttachments.isEmpty) {
      return;
    }
    if (overrideText == null) {
      _inputCtrl.clear();
    }
    _stickToBottom = true;
    _scrollToBottom(force: true);
    await widget.chatController.sendMessage(text);
    _scrollToBottom(force: true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.chatController,
        widget.instanceController,
        widget.sessionTerminalController,
      ]),
      builder: (context, _) {
        final chat = widget.chatController;
        final inst = widget.instanceController;
        final term = widget.sessionTerminalController;
        final session = chat.activeSession;
        final messages = session?.messages ?? const <ChatMessageItem>[];
        final isEmptyChat = messages.isEmpty && !chat.isStreaming;

        final statusColor = inst.httpHealthy
            ? AppTheme.successGreen
            : (inst.serverStatus == ServerStatus.starting ||
                    inst.serverStatus == ServerStatus.running)
                ? AppTheme.warningAmber
                : Colors.white38;

        final switchedSession = session?.id != _lastSessionId;
        if (switchedSession) {
          _lastSessionId = session?.id;
          _stickToBottom = true;
        }

        final sig = Object.hash(
          session?.id,
          messages.length,
          messages.isNotEmpty ? messages.last.content.length : 0,
          messages.isNotEmpty ? messages.last.timeline.length : 0,
          chat.isStreaming,
          chat.streamingContent.length,
          chat.streamingTimeline.length,
          chat.pendingApprovals.length,
        );
        if (sig != _lastRenderedSignature) {
          _lastRenderedSignature = sig;
          _scrollToBottom(
            force: switchedSession,
            jump: switchedSession || chat.isStreaming,
          );
        }

        final workspaceFolderName = chat.effectiveWorkspacePath
            .split('/')
            .where((s) => s.isNotEmpty)
            .lastOrNull ??
            'workspace';

        return Scaffold(
          key: _scaffoldKey,
          drawerEdgeDragWidth: 88,
          drawer: LeftWorkspaceDrawer(
            chatController: chat,
            instanceController: inst,
            onOpenSettings: widget.onOpenSettings,
            onOpenWebUi: widget.onOpenWebUi,
            onOpenInstanceMonitor: widget.onOpenInstanceMonitor,
            onOpenTerminal: widget.onOpenTerminal,
          ),
          endDrawer: RightSessionInfoDrawer(
            chatController: chat,
            instanceController: inst,
            onOpenTerminal: widget.onOpenTerminal,
            onOpenWebUi: widget.onOpenWebUi,
          ),
          body: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (details) {
              final vx = details.primaryVelocity ?? 0;
              if (vx > 420) {
                _scaffoldKey.currentState?.openDrawer();
              } else if (vx < -420) {
                _scaffoldKey.currentState?.openEndDrawer();
              }
            },
            child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF171B27),
                  Color(0xFF141722),
                  Color(0xFF12151F),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  // Floating Pill Top Header (reference design)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                    child: Row(
                      children: [
                        _FrostedCircleButton(
                          tooltip: '工作区与会话',
                          icon: Icons.menu_rounded,
                          onTap: () => _scaffoldKey.currentState?.openDrawer(),
                        ),
                        const SizedBox(width: 8),
                        // Session / Workspace Pill
                        Expanded(
                          flex: isEmptyChat ? 4 : 6,
                          child: TapScale(
                            borderRadius: BorderRadius.circular(24),
                            scaleDown: 0.97,
                            onTap: () =>
                                _scaffoldKey.currentState?.openEndDrawer(),
                            child: Container(
                              height: 44,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: AppTheme.pillSurface
                                    .withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isEmptyChat
                                        ? '新对话'
                                        : (session?.title ?? '新对话'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFECEFF8),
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
                                      Expanded(
                                        child: Text(
                                          '${inst.isRemoteMode ? "远程" : "本机"} · $workspaceFolderName',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.white
                                                .withValues(alpha: 0.55),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (isEmptyChat) ...[
                          const SizedBox(width: 8),
                          // Model Capsule Pill on empty state (just like reference screenshot 2)
                          Flexible(
                            flex: 4,
                            child: TapScale(
                              borderRadius: BorderRadius.circular(24),
                              scaleDown: 0.96,
                              onTap:
                                  inst.httpHealthy ? _showModelPicker : null,
                              child: Container(
                                height: 44,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: AppTheme.pillSurface
                                      .withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        chat.selectedModel.isNotEmpty
                                            ? chat.selectedModel
                                            : '选择模型',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color:
                                          Colors.white.withValues(alpha: 0.65),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        _FrostedCircleButton(
                          tooltip: '命令面板（搜索命令与功能页）',
                          icon: Icons.search_rounded,
                          onTap: _openCommandPalette,
                        ),
                        const SizedBox(width: 8),
                        _FrostedCircleButton(
                          tooltip: 'Web 端工作台（外部插件入口）',
                          icon: Icons.language_rounded,
                          onTap: widget.onOpenWebUi,
                        ),
                        const SizedBox(width: 8),
                        _FrostedCircleButton(
                          tooltip: '新建对话',
                          icon: Icons.edit_square,
                          onTap: inst.httpHealthy
                              ? () => chat.startNewChatDraft()
                              : null,
                        ),
                      ],
                    ),
                  ),

                  // PRoot / Remote backend status banner when not ready
                  if (!inst.httpHealthy)
                    _BackendStatusBanner(
                      controller: inst,
                      onOpenTerminal: widget.onOpenTerminal,
                      onOpenMonitor: inst.isRemoteMode
                          ? widget.onOpenSettings
                          : widget.onOpenInstanceMonitor,
                    ),

                  // Auth prompt banner if backend requires login
                  if (chat.authRequired)
                    Container(
                      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.primarySeed.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.primarySeed.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '当前实例开启了账号认证，请先登录',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          TextButton(
                            onPressed: _showLoginDialog,
                            child: const Text('登录'),
                          ),
                        ],
                      ),
                    ),

                  // Error banner
                  if (chat.errorMessage != null)
                    Container(
                      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.dangerRed.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              size: 16, color: AppTheme.dangerRed),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              chat.errorMessage!,
                              style: const TextStyle(
                                  fontSize: 12, color: AppTheme.dangerRed),
                            ),
                          ),
                          IconButton(
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            onPressed: chat.clearError,
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),

                  // Main Message / Welcome Area
                  Expanded(
                    child: Stack(
                      children: [
                        chat.isLoadingSession
                            ? const Center(child: CircularProgressIndicator())
                            : isEmptyChat
                                ? _EmptyChatWelcome(
                                    chatController: chat,
                                    onQuickPrompt: (prompt) => _send(prompt),
                                    onOpenSettings: widget.onOpenSettings,
                                  )
                                : RefreshIndicator(
                                    onRefresh: chat.refreshActiveSession,
                                    child: ListView.builder(
                                      controller: _scrollCtrl,
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 10, 16, 20),
                                      itemCount: messages.length +
                                          (chat.isStreaming ? 1 : 0),
                                      itemBuilder: (context, index) {
                                        if (index < messages.length) {
                                          final m = messages[index];
                                          return _MessageBubble(
                                            message: m,
                                            api: chat.api,
                                            onRestart: m.id.startsWith('local_')
                                                ? null
                                                : () => chat
                                                    .restartFromMessage(m.id),
                                            onFork: (chat.forkEnabled &&
                                                    !m.id.startsWith('local_'))
                                                ? () async {
                                                    final ok = await chat
                                                        .forkFromMessage(m.id);
                                                    if (ok && context.mounted) {
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(
                                                        const SnackBar(
                                                          content:
                                                              Text('已创建分支会话'),
                                                        ),
                                                      );
                                                    }
                                                  }
                                                : null,
                                          );
                                        }
                                        return _StreamingAssistantBubble(
                                          statusText: chat.streamingStatus,
                                          timeline: chat.streamingTimeline,
                                        );
                                      },
                                    ),
                                  ),
                        Positioned(
                          right: 16,
                          bottom: 12,
                          child: IgnorePointer(
                            ignoring:
                                !(_showScrollToBottomFab && messages.isNotEmpty),
                            child: AnimatedScale(
                              scale: (_showScrollToBottomFab &&
                                      messages.isNotEmpty)
                                  ? 1.0
                                  : 0.72,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutBack,
                              child: AnimatedOpacity(
                                opacity: (_showScrollToBottomFab &&
                                        messages.isNotEmpty)
                                    ? 1.0
                                    : 0.0,
                                duration: const Duration(milliseconds: 160),
                                child: _FrostedCircleButton(
                                  tooltip: '滚动到底部',
                                  icon: Icons.arrow_downward_rounded,
                                  onTap: () {
                                    _stickToBottom = true;
                                    _scrollToBottom(force: true);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Structured Ask-User prompt card
                  if (chat.activeAskUserPrompt != null)
                    AskUserPromptCard(
                      prompt: chat.activeAskUserPrompt!,
                      onSubmit: (answer) => _send(answer),
                    ),

                  // Runtype (Goal / Plan) status bar
                  RuntypeBannerBar(chatController: chat),

                  // Slash Command autocomplete popup
                  if (_inputCtrl.text.startsWith('/') &&
                      !_inputCtrl.text.contains(' '))
                    SlashCommandMenu(
                      query: _inputCtrl.text,
                      onSelect: _handleSlashCommand,
                    ),

                  // Bottom Permission Approval Bar
                  PendingApprovalBar(
                    tasks: chat.pendingApprovals,
                    isDeciding: chat.isDecidingApproval,
                    onDecide: (taskId, approved) =>
                        chat.decideApproval(taskId, approved: approved),
                  ),

                  // Bottom Floating Capsule Composer + Expandable '+' Tray
                  _ChatComposer(
                    controller: _inputCtrl,
                    chatController: chat,
                    enabled: inst.httpHealthy,
                    canOpenTerminal: inst.snapshot.rootfsInstalled ||
                        inst.isSupportedPlatform,
                    terminalAliveCount: term.aliveTabCount,
                    trayOpen: _composerTrayOpen,
                    onToggleTray: () =>
                        setState(() => _composerTrayOpen = !_composerTrayOpen),
                    onPickGallery: () => _pickImage(ImageSource.gallery),
                    onPickCamera: () => _pickImage(ImageSource.camera),
                    onPickFile: _pickAndAttachFile,
                    onOpenSessionTerminal: () {
                      setState(() => _composerTrayOpen = false);
                      widget.onOpenSessionTerminal();
                    },
                    onPickChannel: _showChannelPicker,
                    onPickModel: _showModelPicker,
                    onSend: () {
                      if (_composerTrayOpen) {
                        setState(() => _composerTrayOpen = false);
                      }
                      _send();
                    },
                    onStop: chat.stopGeneration,
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
  }
}

class _FrostedCircleButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  const _FrostedCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: TapScale(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppTheme.pillSurface.withValues(alpha: 0.92),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: onTap == null
                ? Colors.white30
                : const Color(0xFFE0E4F0),
          ),
        ),
      ),
    );
  }
}

class _BackendStatusBanner extends StatelessWidget {
  final InstanceController controller;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenMonitor;

  const _BackendStatusBanner({
    required this.controller,
    required this.onOpenTerminal,
    required this.onOpenMonitor,
  });

  @override
  Widget build(BuildContext context) {
    if (controller.isRemoteMode) {
      return Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.dangerRed.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 17, color: AppTheme.dangerRed),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '无法连接远程实例 (${controller.serverUrl})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            TextButton(
              onPressed: () => controller.checkHealthNow(),
              child: const Text('重试'),
            ),
            TextButton(
              onPressed: onOpenMonitor,
              child: const Text('设置'),
            ),
          ],
        ),
      );
    }

    final isStarting = controller.serverStatus == ServerStatus.starting ||
        controller.serverStatus == ServerStatus.running;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.pillSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          if (isStarting)
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.power_settings_new_rounded,
                size: 17, color: AppTheme.warningAmber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isStarting
                  ? 'PRoot 后端正在启动 (${controller.serverUrl})...'
                  : '本地 PRoot 服务端未启动',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          if (!isStarting && controller.snapshot.isFullyInstalled)
            TextButton(
              onPressed: () => controller.startServer(),
              child: const Text('启动'),
            ),
          TextButton(
            onPressed: isStarting ? onOpenTerminal : onOpenMonitor,
            child: Text(isStarting ? '日志' : '状态'),
          ),
        ],
      ),
    );
  }
}

class _EmptyChatWelcome extends StatelessWidget {
  final ChatController chatController;
  final ValueChanged<String> onQuickPrompt;
  final VoidCallback onOpenSettings;

  const _EmptyChatWelcome({
    required this.chatController,
    required this.onQuickPrompt,
    required this.onOpenSettings,
  });

  String _greetingText() {
    final h = DateTime.now().hour;
    if (h < 6) return '夜深了';
    if (h < 12) return '早上好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  @override
  Widget build(BuildContext context) {
    final session = chatController.activeSession;
    final currentRunMode = session?.runMode ?? 'assistant';
    final currentApproval = session?.connectorApprovalMode ?? 'sandbox';

    final modeLabel = currentRunMode == 'chat' ? '纯对话模式' : '标准模式';
    final approvalLabel = switch (currentApproval) {
      'full_access' => '完全自动允许',
      'assistant' => '每次执行审批',
      _ => '工作区内修改',
    };

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _greetingText(),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: Color(0xFFF0F3FA),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '今天想做点什么？',
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 18),

            // Inline mode & approval selector row (matching reference screenshot 2)
            Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                PopupMenuButton<String>(
                  onSelected: (mode) {
                    if (session != null) {
                      chatController.updateActiveSessionSettings(
                        session.copyWith(runMode: mode),
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'assistant', child: Text('标准模式（启用工具调用）')),
                    PopupMenuItem(value: 'chat', child: Text('纯对话模式')),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.build_outlined,
                          size: 14, color: Colors.white.withValues(alpha: 0.65)),
                      const SizedBox(width: 5),
                      Text(
                        modeLabel,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          size: 17, color: Colors.white.withValues(alpha: 0.5)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (mode) {
                    if (session != null) {
                      chatController.updateActiveSessionSettings(
                        session.copyWith(
                          connectorApprovalMode: mode,
                          connectorAutoApprove: mode == 'full_access',
                        ),
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'sandbox', child: Text('工作区内修改（沙箱模式）')),
                    PopupMenuItem(value: 'assistant', child: Text('每次执行审批')),
                    PopupMenuItem(
                        value: 'full_access', child: Text('完全自动允许')),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_outlined,
                          size: 14, color: Colors.white.withValues(alpha: 0.65)),
                      const SizedBox(width: 5),
                      Text(
                        approvalLabel,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          size: 17, color: Colors.white.withValues(alpha: 0.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 2x2 Quick Action Grid (matching reference screenshot 2)
            Row(
              children: [
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.folder_outlined,
                    iconColor: AppTheme.successGreen,
                    title: '看看工作区',
                    onTap: () => onQuickPrompt('帮我查看当前工作区的目录结构和文件'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.code_rounded,
                    iconColor: AppTheme.accentViolet,
                    title: '写个小脚本',
                    onTap: () => onQuickPrompt('帮我在工作区里写一个实用的自动化小脚本'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.terminal_rounded,
                    iconColor: AppTheme.warningAmber,
                    title: '新建项目',
                    onTap: () => onQuickPrompt('帮我在当前工作区初始化一个新项目'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.lightbulb_outline_rounded,
                    iconColor: const Color(0xFF60A5FA),
                    title: '讲讲 Git',
                    onTap: () => onQuickPrompt('帮我检查工作区的 Git 状态并讲解常用操作'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Subtle tip bar
            TapScale(
              borderRadius: BorderRadius.circular(12),
              scaleDown: 0.97,
              onTap: onOpenSettings,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lightbulb_outline_rounded,
                        size: 15, color: AppTheme.warningAmber.withValues(alpha: 0.85)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        chatController.selectedModel.isEmpty
                            ? '尚未配置模型，点此进入设置添加渠道与模型'
                            : '点击设置可管理渠道、模型、助理以及切换远程实例',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.48),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded,
                        size: 16, color: Colors.white.withValues(alpha: 0.35)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      borderRadius: BorderRadius.circular(18),
      scaleDown: 0.95,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.bgElevated.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.07),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFE5E9F4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessageItem message;
  final VeloceApiClient api;
  final VoidCallback? onRestart;
  final VoidCallback? onFork;

  const _MessageBubble({
    required this.message,
    required this.api,
    this.onRestart,
    this.onFork,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final imageAtts = message.attachments.where((a) => a.isImage).toList();

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.80,
          ),
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF283044),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(6),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (imageAtts.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final att in imageAtts)
                      ChatImageThumbnail(
                        imageUrl: api.fileDownloadUrl(att.id),
                        headers: api.authHeaders(),
                        name: att.name,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              SelectableText(
                message.visibleText,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.5,
                  color: Color(0xFFF0F3FA),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Assistant message: flows directly on the dark canvas like reference screenshot 1
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.timeline.isNotEmpty)
            ConversationTimelineView(segments: message.timeline)
          else ...[
            if (message.operations.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OperationTimeline(operations: message.operations),
              ),
            if (message.visibleText.trim().isNotEmpty)
              MarkdownBody(
                data: message.visibleText,
                selectable: true,
                styleSheet:
                    MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                  p: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: Color(0xFFE6E9F2),
                  ),
                  code: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    backgroundColor: Color(0xFF232838),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              TapScale(
                borderRadius: BorderRadius.circular(8),
                scaleDown: 0.88,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message.visibleText));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('已复制回复内容'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.copy_rounded,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.38),
                  ),
                ),
              ),
              if (onRestart != null) ...[
                const SizedBox(width: 8),
                TapScale(
                  borderRadius: BorderRadius.circular(8),
                  scaleDown: 0.88,
                  onTap: onRestart,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      Icons.replay_rounded,
                      size: 15,
                      color: Colors.white.withValues(alpha: 0.38),
                    ),
                  ),
                ),
              ],
              if (onFork != null) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: '从此消息分叉新会话',
                  child: TapScale(
                    borderRadius: BorderRadius.circular(8),
                    scaleDown: 0.88,
                    onTap: onFork,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.call_split_rounded,
                        size: 15,
                        color: Colors.white.withValues(alpha: 0.38),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StreamingAssistantBubble extends StatelessWidget {
  final String statusText;
  final List<TimelineSegment> timeline;

  const _StreamingAssistantBubble({
    required this.statusText,
    required this.timeline,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (timeline.isNotEmpty) ...[
            ConversationTimelineView(segments: timeline, live: true),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText.isNotEmpty ? statusText : '正在处理...',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChatComposer extends StatelessWidget {
  final TextEditingController controller;
  final ChatController chatController;
  final bool enabled;
  final bool canOpenTerminal;
  final int terminalAliveCount;
  final bool trayOpen;
  final VoidCallback onToggleTray;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onPickFile;
  final VoidCallback onOpenSessionTerminal;
  final VoidCallback onPickChannel;
  final VoidCallback onPickModel;
  final VoidCallback onSend;
  final VoidCallback onStop;

  const _ChatComposer({
    required this.controller,
    required this.chatController,
    required this.enabled,
    required this.canOpenTerminal,
    required this.terminalAliveCount,
    required this.trayOpen,
    required this.onToggleTray,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onPickFile,
    required this.onOpenSessionTerminal,
    required this.onPickChannel,
    required this.onPickModel,
    required this.onSend,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final attachments = chatController.pendingAttachments;
    final channelName = chatController.selectedChannel?.name ?? '渠道';
    final modelName = chatController.selectedModel.isNotEmpty
        ? chatController.selectedModel
        : '选择模型';
    final session = chatController.activeSession;
    final approvalMode = session?.connectorApprovalMode ?? 'sandbox';
    final trayEnabled =
        (enabled || canOpenTerminal) && !chatController.isUploadingFile;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Attached files strip
          if (attachments.isNotEmpty)
            Container(
              height: 36,
              margin: const EdgeInsets.only(bottom: 6),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: attachments.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final f = attachments[idx];
                  return InputChip(
                    avatar: const Icon(Icons.insert_drive_file_outlined,
                        size: 14),
                    label: Text(f.name, style: const TextStyle(fontSize: 12)),
                    onDeleted: () => chatController.removeAttachment(f.id),
                  );
                },
              ),
            ),

          // Compact frosted Channel & Model selector strip
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
            child: Row(
              children: [
                TapScale(
                  borderRadius: BorderRadius.circular(14),
                  scaleDown: 0.95,
                  onTap: enabled ? onPickChannel : null,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.pillSurface.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.hub_outlined,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.6)),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 100),
                          child: Text(
                            channelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: TapScale(
                    borderRadius: BorderRadius.circular(14),
                    scaleDown: 0.95,
                    onTap: enabled ? onPickModel : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.pillSurface.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.smart_toy_outlined,
                              size: 13, color: AppTheme.primarySeed),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              modelName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                          Icon(Icons.keyboard_arrow_down_rounded,
                              size: 15,
                              color: Colors.white.withValues(alpha: 0.5)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Floating Capsule Input Bar
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            decoration: BoxDecoration(
              color: AppTheme.pillSurface.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.09),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Left '+' toggle expandable tray (Gallery / Camera / File / Terminal + Permissions)
                PressScaleWrapper(
                  enabled: trayEnabled,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        tooltip: '展开附件、终端与权限选项',
                        onPressed: trayEnabled ? onToggleTray : null,
                        icon: chatController.isUploadingFile
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : AnimatedRotation(
                                turns: trayOpen ? 0.125 : 0.0,
                                duration: const Duration(milliseconds: 180),
                                child: const Icon(Icons.add_rounded, size: 24),
                              ),
                      ),
                      if (terminalAliveCount > 0 && !trayOpen)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: AppTheme.successGreen,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppTheme.pillSurface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Borderless input
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: enabled && !chatController.isStreaming,
                    minLines: 1,
                    maxLines: 5,
                    style: const TextStyle(fontSize: 14.5),
                    decoration: InputDecoration(
                      hintText:
                          enabled ? '给 Veloce Lab 发消息 ...' : '等待实例连接...',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 12),
                    ),
                  ),
                ),

                // Right Send / Stop circular button
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 170),
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: FadeTransition(opacity: anim, child: child),
                  ),
                  child: chatController.isRunActive
                      ? PressScaleWrapper(
                          key: const ValueKey('stop_btn'),
                          child: IconButton.filled(
                            tooltip: '停止会话执行',
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.dangerRed,
                            ),
                            onPressed: onStop,
                            icon: const Icon(Icons.stop_rounded,
                                color: Colors.white, size: 20),
                          ),
                        )
                      : PressScaleWrapper(
                          key: const ValueKey('send_btn'),
                          enabled: enabled,
                          child: IconButton.filled(
                            tooltip: '发送',
                            style: IconButton.styleFrom(
                              backgroundColor: enabled
                                  ? AppTheme.primarySeed
                                  : Colors.white.withValues(alpha: 0.1),
                            ),
                            onPressed: enabled ? onSend : null,
                            icon: const Icon(Icons.arrow_upward_rounded,
                                color: Colors.white, size: 20),
                          ),
                        ),
                ),
              ],
            ),
          ),

          // Expandable '+' Action Tray: Gallery / Camera / File / Terminal + Permission Mode Switcher
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            sizeCurve: Curves.easeOutCubic,
            crossFadeState:
                trayOpen ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            secondChild: const SizedBox.shrink(),
            firstChild: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.bgElevated,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _TrayTileButton(
                          icon: Icons.photo_library_outlined,
                          color: const Color(0xFF60A5FA),
                          label: '相册',
                          onTap: enabled ? onPickGallery : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TrayTileButton(
                          icon: Icons.photo_camera_outlined,
                          color: AppTheme.accentViolet,
                          label: '拍照',
                          onTap: enabled ? onPickCamera : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TrayTileButton(
                          icon: Icons.folder_open_rounded,
                          color: AppTheme.successGreen,
                          label: '文件',
                          onTap: enabled ? onPickFile : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TrayTileButton(
                          icon: Icons.terminal_rounded,
                          color: AppTheme.warningAmber,
                          label: '终端',
                          badgeCount: terminalAliveCount,
                          onTap: canOpenTerminal ? onOpenSessionTerminal : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '执行权限',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final item in const [
                        ('sandbox', Icons.shield_outlined, '沙箱'),
                        ('full_access', Icons.bolt_rounded, '完全允许'),
                        ('assistant', Icons.verified_user_outlined, '辅助批准'),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: TapScale(
                              borderRadius: BorderRadius.circular(14),
                              scaleDown: 0.94,
                              onTap: () {
                                if (session != null) {
                                  chatController.updateActiveSessionSettings(
                                    session.copyWith(
                                      connectorApprovalMode: item.$1,
                                      connectorAutoApprove:
                                          item.$1 == 'full_access',
                                    ),
                                  );
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: approvalMode == item.$1
                                      ? AppTheme.primarySeed
                                          .withValues(alpha: 0.24)
                                      : AppTheme.pillSurface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: approvalMode == item.$1
                                        ? AppTheme.primarySeed
                                        : Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      item.$2,
                                      size: 14,
                                      color: approvalMode == item.$1
                                          ? AppTheme.primarySeed
                                          : Colors.white60,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        item.$3,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: approvalMode == item.$1
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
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

class _TrayTileButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int badgeCount;
  final VoidCallback? onTap;

  const _TrayTileButton({
    required this.icon,
    required this.color,
    required this.label,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return TapScale(
      borderRadius: BorderRadius.circular(14),
      scaleDown: 0.92,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.pillSurface.withValues(alpha: disabled ? 0.5 : 1.0),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.07),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: disabled ? Colors.white24 : color,
                ),
                if (badgeCount > 0)
                  Positioned(
                    right: -9,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppTheme.successGreen,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$badgeCount',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: disabled ? Colors.white30 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

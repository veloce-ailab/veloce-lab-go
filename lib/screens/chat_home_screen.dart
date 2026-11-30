import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../models/chat_models.dart';
import '../models/instance_state.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_drawers.dart';
import '../widgets/operation_timeline.dart';

class ChatHomeScreen extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;
  final VoidCallback onOpenWebUi;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenInstanceMonitor;
  final VoidCallback onOpenTerminal;

  const ChatHomeScreen({
    super.key,
    required this.chatController,
    required this.instanceController,
    required this.onOpenWebUi,
    required this.onOpenSettings,
    required this.onOpenInstanceMonitor,
    required this.onOpenTerminal,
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
  String? _lastSessionId;
  int _lastRenderedSignature = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollCtrl.removeListener(_onScroll);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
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

  Future<void> _pickAndAttachFile() async {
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
                      widget.onOpenWebUi();
                    },
                    icon: const Icon(Icons.language_rounded, size: 16),
                    label: const Text('去 Web 端管理渠道'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (catalog.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      '暂无可用渠道。请点击右上角前往 Web 端添加上游渠道并同步模型。',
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
                height: MediaQuery.of(ctx).size.height * 0.62,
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
                        if (widget.chatController.selectedChannel != null)
                          Chip(
                            label: Text(
                              widget.chatController.selectedChannel!.name,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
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
                                    ? '当前渠道下暂无启用模型，请前往 Web 端配置'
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
              widget.chatController.errorMessage ?? '登录失败，请检查用户名或密码'),
        ),
      );
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text;
    if (text.trim().isEmpty && widget.chatController.pendingAttachments.isEmpty) {
      return;
    }
    _inputCtrl.clear();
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
      ]),
      builder: (context, _) {
        final chat = widget.chatController;
        final inst = widget.instanceController;
        final session = chat.activeSession;
        final messages = session?.messages ?? const <ChatMessageItem>[];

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

        return Scaffold(
          key: _scaffoldKey,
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
          appBar: AppBar(
            leading: IconButton(
              tooltip: '工作区与会话列表',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            titleSpacing: 0,
            title: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _scaffoldKey.currentState?.openEndDrawer(),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session?.title ?? 'Veloce Lab Go',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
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
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            chat.selectedModel.isNotEmpty
                                ? chat.selectedModel
                                : (inst.httpHealthy
                                    ? chat.effectiveWorkspacePath
                                    : '本地 PRoot 服务未就绪'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: '新建会话',
                icon: const Icon(Icons.add_comment_outlined, size: 21),
                onPressed: inst.httpHealthy ? () => chat.createNewSession() : null,
              ),
              IconButton(
                tooltip: '打开 Web 端工作台（支持外部 Web 插件）',
                icon: const Icon(Icons.language_rounded, size: 21),
                onPressed: widget.onOpenWebUi,
              ),
              IconButton(
                tooltip: '会话信息与设置',
                icon: const Icon(Icons.info_outline_rounded, size: 21),
                onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
              ),
            ],
          ),
          body: Column(
            children: [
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
                MaterialBanner(
                  backgroundColor: AppTheme.primarySeed.withValues(alpha: 0.14),
                  content: const Text('当前 Veloce Lab 实例开启了账号认证，请先登录。'),
                  actions: [
                    TextButton(
                      onPressed: _showLoginDialog,
                      child: const Text('账号登录'),
                    ),
                    TextButton(
                      onPressed: widget.onOpenWebUi,
                      child: const Text('Web 端登录'),
                    ),
                  ],
                ),

              // Error banner
              if (chat.errorMessage != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: AppTheme.dangerRed.withValues(alpha: 0.16),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 16, color: AppTheme.dangerRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          chat.errorMessage!,
                          style: const TextStyle(
                              fontSize: 12.5, color: Colors.redAccent),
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

              // Main Message Area
              Expanded(
                child: Stack(
                  children: [
                    chat.isLoadingSession
                        ? const Center(child: CircularProgressIndicator())
                        : (messages.isEmpty && !chat.isStreaming)
                            ? _EmptyChatWelcome(
                                workspacePath: chat.effectiveWorkspacePath,
                                modelName: chat.selectedModel,
                                channelName: chat.selectedChannel?.name ?? '',
                                onPromptTap: (prompt) {
                                  _inputCtrl.text = prompt;
                                },
                                onOpenWebUi: widget.onOpenWebUi,
                              )
                            : RefreshIndicator(
                                onRefresh: chat.refreshActiveSession,
                                child: ListView.builder(
                                  controller: _scrollCtrl,
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 12, 12, 16),
                                  itemCount: messages.length +
                                      (chat.isStreaming ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index < messages.length) {
                                      final m = messages[index];
                                      return _MessageBubble(
                                        message: m,
                                        onRestart: m.id.startsWith('local_')
                                            ? null
                                            : () =>
                                                chat.restartFromMessage(m.id),
                                      );
                                    }
                                    return _StreamingAssistantBubble(
                                      statusText: chat.streamingStatus,
                                      timeline: chat.streamingTimeline,
                                    );
                                  },
                                ),
                              ),
                    if (_showScrollToBottomFab && messages.isNotEmpty)
                      Positioned(
                        right: 14,
                        bottom: 12,
                        child: FloatingActionButton.small(
                          heroTag: 'scroll_to_bottom',
                          tooltip: '滚动到底部',
                          onPressed: () {
                            _stickToBottom = true;
                            _scrollToBottom(force: true);
                          },
                          child: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                      ),
                  ],
                ),
              ),

              // Bottom Permission Approval Bar (shown when tools/commands request approval)
              PendingApprovalBar(
                tasks: chat.pendingApprovals,
                isDeciding: chat.isDecidingApproval,
                onDecide: (taskId, approved) =>
                    chat.decideApproval(taskId, approved: approved),
              ),

              // Bottom Composer (attachments + input + file/channel/model bar)
              _ChatComposer(
                controller: _inputCtrl,
                chatController: chat,
                enabled: inst.httpHealthy,
                onPickFile: _pickAndAttachFile,
                onPickChannel: _showChannelPicker,
                onPickModel: _showModelPicker,
                onSend: _send,
                onStop: chat.stopGeneration,
              ),
            ],
          ),
        );
      },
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
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        color: AppTheme.dangerRed.withValues(alpha: 0.14),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 18, color: Colors.redAccent),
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
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: (isStarting ? AppTheme.warningAmber : AppTheme.primarySeed)
          .withValues(alpha: 0.14),
      child: Row(
        children: [
          if (isStarting)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.power_settings_new_rounded,
                size: 18, color: AppTheme.warningAmber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isStarting
                  ? 'PRoot 后端正在启动 (${controller.serverUrl})...'
                  : '本地 PRoot 服务端未启动，启动后即可开始对话',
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
            child: Text(isStarting ? '看日志' : '状态'),
          ),
        ],
      ),
    );
  }
}

class _EmptyChatWelcome extends StatelessWidget {
  final String workspacePath;
  final String modelName;
  final String channelName;
  final ValueChanged<String> onPromptTap;
  final VoidCallback onOpenWebUi;

  const _EmptyChatWelcome({
    required this.workspacePath,
    required this.modelName,
    required this.channelName,
    required this.onPromptTap,
    required this.onOpenWebUi,
  });

  static const _suggestions = [
    '帮我检查当前工作区目录结构',
    '总结一下今天的工作计划',
    '写一个 Python 脚本处理 JSON 数据',
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primarySeed, AppTheme.accentViolet],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Veloce Lab Go',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              '工作区: $workspacePath',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            if (modelName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                channelName.isNotEmpty
                    ? '$channelName · $modelName'
                    : modelName,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onOpenWebUi,
                icon: const Icon(Icons.language_rounded, size: 17),
                label: const Text('前往 Web 端配置渠道与模型'),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _suggestions
                  .map(
                    (s) => ActionChip(
                      label: Text(s, style: const TextStyle(fontSize: 12.5)),
                      onPressed: () => onPromptTap(s),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  final ChatMessageItem message;
  final VoidCallback? onRestart;

  const _MessageBubble({
    required this.message,
    this.onRestart,
  });

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _showReasoning = false;

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final isUser = msg.role == 'user';

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.82,
          ),
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.primarySeed.withValues(alpha: 0.28),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
            border: Border.all(
              color: AppTheme.primarySeed.withValues(alpha: 0.4),
            ),
          ),
          child: SelectableText(
            msg.visibleText,
            style: const TextStyle(fontSize: 14.5, height: 1.45),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF131A2A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.timeline.isNotEmpty)
              ConversationTimelineView(segments: msg.timeline)
            else ...[
              if (msg.operations.isNotEmpty)
                OperationTimeline(operations: msg.operations)
              else if (msg.reasoning.isNotEmpty) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _showReasoning = !_showReasoning),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.psychology_outlined,
                            size: 16, color: AppTheme.accentViolet),
                        const SizedBox(width: 6),
                        Text(
                          _showReasoning ? '收起思考过程' : '查看思考过程',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.accentViolet,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Icon(
                          _showReasoning
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 16,
                          color: AppTheme.accentViolet,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showReasoning)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 4, bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      msg.reasoning,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
              ],
              MarkdownBody(
                data: msg.visibleText.isEmpty ? '*(空回复)*' : msg.visibleText,
                selectable: true,
                styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                    .copyWith(
                  p: const TextStyle(fontSize: 14.5, height: 1.5),
                  code: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    backgroundColor: Color(0xFF0A0E17),
                  ),
                  codeblockDecoration: BoxDecoration(
                    color: const Color(0xFF0A0E17),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.onRestart != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: widget.onRestart,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.replay_rounded,
                        size: 15,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.visibleText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已复制回复内容'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 15,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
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
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131A2A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.primarySeed.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText.isNotEmpty ? statusText : '正在生成...',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ],
          ),
          if (timeline.isNotEmpty) ...[
            const SizedBox(height: 10),
            ConversationTimelineView(segments: timeline, live: true),
          ],
        ],
      ),
    );
  }
}

class _ChatComposer extends StatelessWidget {
  final TextEditingController controller;
  final ChatController chatController;
  final bool enabled;
  final VoidCallback onPickFile;
  final VoidCallback onPickChannel;
  final VoidCallback onPickModel;
  final VoidCallback onSend;
  final VoidCallback onStop;

  const _ChatComposer({
    required this.controller,
    required this.chatController,
    required this.enabled,
    required this.onPickFile,
    required this.onPickChannel,
    required this.onPickModel,
    required this.onSend,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final attachments = chatController.pendingAttachments;
    final channelName = chatController.selectedChannel?.name ?? '选择渠道';
    final modelName = chatController.selectedModel.isNotEmpty
        ? chatController.selectedModel
        : '选择模型';

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101626),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pending attachments strip
              if (attachments.isNotEmpty)
                Container(
                  height: 36,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: attachments.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final f = attachments[idx];
                      return InputChip(
                        avatar: const Icon(Icons.insert_drive_file_outlined,
                            size: 15),
                        label: Text(
                          f.name,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onDeleted: () =>
                            chatController.removeAttachment(f.id),
                      );
                    },
                  ),
                ),

              // Text input + Send/Stop button
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      enabled: enabled && !chatController.isStreaming,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: enabled ? '给 Veloce Lab 发送消息...' : '等待服务启动...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (chatController.isStreaming)
                    IconButton.filled(
                      tooltip: '停止生成',
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.dangerRed,
                      ),
                      onPressed: onStop,
                      icon: const Icon(Icons.stop_rounded, color: Colors.white),
                    )
                  else
                    IconButton.filled(
                      tooltip: '发送',
                      onPressed: enabled ? onSend : null,
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                ],
              ),

              const SizedBox(height: 8),

              // Bottom action bar: Add File + Channel Switcher + Model Switcher
              Row(
                children: [
                  // Add file button
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: enabled && !chatController.isUploadingFile
                        ? onPickFile
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (chatController.isUploadingFile)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            const Icon(Icons.attach_file_rounded, size: 16),
                          const SizedBox(width: 4),
                          const Text('文件', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Channel selector chip
                  Flexible(
                    flex: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: enabled ? onPickChannel : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.hub_outlined,
                                size: 15, color: AppTheme.accentViolet),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                channelName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down_rounded, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Model selector chip
                  Flexible(
                    flex: 3,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: enabled ? onPickModel : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.primarySeed.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppTheme.primarySeed.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.smart_toy_outlined,
                                size: 15, color: AppTheme.primarySeed),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                modelName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down_rounded, size: 16),
                          ],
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
    );
  }
}

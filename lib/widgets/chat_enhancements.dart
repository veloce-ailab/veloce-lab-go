import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../models/chat_models.dart';
import '../models/workspace_tools_models.dart';
import '../services/chat_controller.dart';
import '../theme/app_theme.dart';

/// Above-composer bar for `runtype` (Goal & Plan mode).
class RuntypeBannerBar extends StatelessWidget {
  final ChatController chatController;

  const RuntypeBannerBar({super.key, required this.chatController});

  Future<void> _showGoalDialog(BuildContext context, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final res = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('设置长期目标 (/goal)'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '描述本次会话要自动持续推进的目标（留空可清除）',
          ),
        ),
        actions: [
          if (initial.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(''),
              child: const Text('清除目标',
                  style: TextStyle(color: AppTheme.dangerRed)),
            ),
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
      await chatController.setRuntypeGoal(res);
    }
  }

  Future<void> _showReviseDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final feedback = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改计划意见'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '告诉助理希望如何调整计划...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('提交修订'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (feedback != null && feedback.isNotEmpty) {
      await chatController.reviseRuntypePlan(feedback);
    }
  }

  void _showPlanDetailSheet(BuildContext context, RuntypeState state) {
    final text = state.hasPendingPlan ? state.pendingPlan : state.plan;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.94,
        builder: (_, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Icon(
                    state.hasPendingPlan
                        ? Icons.pending_actions_rounded
                        : Icons.fact_check_outlined,
                    size: 20,
                    color: AppTheme.primarySeed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.hasPendingPlan ? '待审批执行计划' : '当前执行计划',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.all(16),
                child: MarkdownBody(data: text, selectable: true),
              ),
            ),
            if (state.hasPendingPlan)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _showReviseDialog(context);
                        },
                        child: const Text('提修改意见'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          chatController.approveRuntypePlan();
                        },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('批准并执行'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rt = chatController.runtypeState;
    if (!rt.hasGoal &&
        !rt.isPlanMode &&
        !rt.hasPendingPlan &&
        !rt.hasApprovedPlan) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rt.hasPendingPlan)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              color: AppTheme.primarySeed.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.fact_check_outlined,
                            size: 16, color: AppTheme.primarySeed),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            '助理已生成执行计划，等待确认',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _showPlanDetailSheet(context, rt),
                          child: const Text('查看全文'),
                        ),
                      ],
                    ),
                    if (rt.pendingSummary.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          rt.pendingSummary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => _showReviseDialog(context),
                          child: const Text('修改意见'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: chatController.approveRuntypePlan,
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('批准执行'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (rt.isPlanMode)
                InputChip(
                  avatar: Icon(Icons.architecture_rounded,
                      size: 15, color: AppTheme.primarySeed),
                  label: const Text('Plan 模式', style: TextStyle(fontSize: 11.5)),
                  visualDensity: VisualDensity.compact,
                  onDeleted: chatController.toggleRuntypePlanMode,
                  onPressed: rt.hasApprovedPlan
                      ? () => _showPlanDetailSheet(context, rt)
                      : null,
                ),
              if (rt.hasApprovedPlan && !rt.hasPendingPlan)
                InputChip(
                  avatar: const Icon(Icons.checklist_rounded,
                      size: 15, color: AppTheme.successGreen),
                  label: Text(
                    rt.planSummary.isNotEmpty ? rt.planSummary : '已批准计划',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showPlanDetailSheet(context, rt),
                  onDeleted: chatController.clearRuntypePlan,
                ),
              if (rt.hasGoal)
                InputChip(
                  avatar: Icon(
                    rt.goalDone ? Icons.flag_rounded : Icons.outlined_flag_rounded,
                    size: 15,
                    color: rt.goalDone
                        ? AppTheme.successGreen
                        : AppTheme.warningAmber,
                  ),
                  label: Text(
                    '目标: ${rt.goal}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showGoalDialog(context, rt.goal),
                  onDeleted: () => chatController.setRuntypeGoal(''),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Interactive card for `ask_user` tool calls.
class AskUserPromptCard extends StatefulWidget {
  final AskUserPrompt prompt;
  final ValueChanged<String> onSubmit;

  const AskUserPromptCard({
    super.key,
    required this.prompt,
    required this.onSubmit,
  });

  @override
  State<AskUserPromptCard> createState() => _AskUserPromptCardState();
}

class _AskUserPromptCardState extends State<AskUserPromptCard> {
  final Set<String> _selected = {};
  final _customCtrl = TextEditingController();

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parts = <String>[
      ..._selected,
      if (_customCtrl.text.trim().isNotEmpty) _customCtrl.text.trim(),
    ];
    if (parts.isEmpty) return;
    widget.onSubmit(parts.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prompt;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      color: AppTheme.accentViolet.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.help_outline_rounded,
                    size: 18, color: AppTheme.accentViolet),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    p.question,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (p.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                p.note,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.65),
                ),
              ),
            ],
            if (p.options.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final opt in p.options)
                    FilterChip(
                      selected: _selected.contains(opt.label),
                      label: Text(opt.label),
                      tooltip: opt.description.isNotEmpty ? opt.description : null,
                      onSelected: (v) {
                        setState(() {
                          if (!p.multiSelect) _selected.clear();
                          if (v) {
                            _selected.add(opt.label);
                          } else {
                            _selected.remove(opt.label);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
            if (p.allowCustom) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _customCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '补充说明或自定义回答...',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed:
                    (_selected.isNotEmpty || _customCtrl.text.trim().isNotEmpty)
                        ? _submit
                        : null,
                icon: const Icon(Icons.send_rounded, size: 15),
                label: const Text('提交回答'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Slash command popup shown above the composer when typing `/...`.
class SlashCommandMenu extends StatelessWidget {
  final String query;
  final ValueChanged<String> onSelect;

  const SlashCommandMenu({
    super.key,
    required this.query,
    required this.onSelect,
  });

  static const List<(String, String, IconData)> _commands = [
    ('/file', '从手机上传文件作为附件', Icons.attach_file_rounded),
    ('/files', '从服务端文件库选择文件', Icons.folder_copy_outlined),
    ('/compact', '压缩当前会话上下文', Icons.compress_rounded),
    ('/goal', '设置或清除会话长期目标', Icons.outlined_flag_rounded),
    ('/plan', '切换 Plan 计划模式', Icons.architecture_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final filtered = _commands
        .where((c) => c.$1.startsWith(q) || q == '/')
        .toList();
    if (filtered.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in filtered)
            ListTile(
              dense: true,
              leading: Icon(c.$3, size: 18, color: AppTheme.primarySeed),
              title: Text(
                c.$1,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(c.$2, style: const TextStyle(fontSize: 11.5)),
              onTap: () => onSelect(c.$1),
            ),
        ],
      ),
    );
  }
}

/// Session Task Plan bottom sheet.
Future<void> showSessionTasksSheet(
  BuildContext context,
  ChatController chatController,
) async {
  final titleCtrl = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: chatController,
      builder: (_, __) {
        final tasks = chatController.sessionTasks;
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                  child: Row(
                    children: [
                      Icon(Icons.checklist_rounded,
                          size: 20, color: AppTheme.primarySeed),
                      const SizedBox(width: 8),
                      Text(
                        '任务计划 (${tasks.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: tasks.isEmpty
                      ? const Center(child: Text('当前会话暂无任务项'))
                      : ListView.builder(
                          itemCount: tasks.length,
                          itemBuilder: (_, i) {
                            final t = tasks[i];
                            final nextStatus = switch (t.status) {
                              'pending' => 'in_progress',
                              'in_progress' => 'completed',
                              'completed' => 'pending',
                              _ => 'pending',
                            };
                            final icon = switch (t.status) {
                              'completed' => Icons.check_circle_rounded,
                              'in_progress' => Icons.timelapse_rounded,
                              'skipped' => Icons.remove_circle_outline_rounded,
                              _ => Icons.radio_button_unchecked_rounded,
                            };
                            final color = switch (t.status) {
                              'completed' => AppTheme.successGreen,
                              'in_progress' => AppTheme.warningAmber,
                              _ => Colors.grey,
                            };
                            return ListTile(
                              leading: IconButton(
                                icon: Icon(icon, color: color),
                                onPressed: () => chatController
                                    .updateSessionTaskStatus(t.id, nextStatus),
                              ),
                              title: Text(
                                t.title,
                                style: TextStyle(
                                  decoration: t.status == 'completed'
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              subtitle: t.description.isNotEmpty
                                  ? Text(t.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis)
                                  : null,
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18, color: AppTheme.dangerRed),
                                onPressed: () =>
                                    chatController.deleteSessionTask(t.id),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: '添加任务标题...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          if (titleCtrl.text.trim().isEmpty) return;
                          await chatController.addSessionTask(titleCtrl.text);
                          titleCtrl.clear();
                        },
                        child: const Text('添加'),
                      ),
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
  titleCtrl.dispose();
}

/// Inline image thumbnail widget for chat message attachments.
class ChatImageThumbnail extends StatelessWidget {
  final String imageUrl;
  final Map<String, String> headers;
  final String name;

  const ChatImageThumbnail({
    super.key,
    required this.imageUrl,
    required this.headers,
    required this.name,
  });

  void _openFullScreen(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(imageUrl, headers: headers),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openFullScreen(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180, maxHeight: 140),
          child: Image.network(
            imageUrl,
            headers: headers,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.image_not_supported_outlined, size: 15),
                  const SizedBox(width: 6),
                  Text(name, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Global command palette entry definition.
class PaletteAction {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onRun;

  const PaletteAction({
    required this.id,
    required this.title,
    this.subtitle = '',
    required this.icon,
    required this.onRun,
  });
}

Future<void> showCommandPaletteDialog(
  BuildContext context, {
  required List<PaletteAction> actions,
  required List<ChatSessionItem> sessions,
  required ValueChanged<String> onSelectSession,
}) async {
  String query = '';
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final q = query.trim().toLowerCase();
        final matchedActions = actions
            .where((a) =>
                q.isEmpty ||
                a.title.toLowerCase().contains(q) ||
                a.subtitle.toLowerCase().contains(q))
            .toList();
        final matchedSessions = sessions
            .where((s) => !s.archived && (q.isEmpty || s.title.toLowerCase().contains(q)))
            .take(8)
            .toList();

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 40),
          child: SizedBox(
            height: 480,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: '搜索命令、功能页或会话...',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    children: [
                      if (matchedActions.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 10, 14, 4),
                          child: Text('快捷命令与功能页',
                              style: TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w600)),
                        ),
                        for (final a in matchedActions)
                          ListTile(
                            dense: true,
                            leading: Icon(a.icon,
                                size: 19, color: AppTheme.primarySeed),
                            title: Text(a.title,
                                style: const TextStyle(fontSize: 13.5)),
                            subtitle: a.subtitle.isNotEmpty
                                ? Text(a.subtitle,
                                    style: const TextStyle(fontSize: 11.5))
                                : null,
                            onTap: () {
                              Navigator.of(ctx).pop();
                              a.onRun();
                            },
                          ),
                      ],
                      if (matchedSessions.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 10, 14, 4),
                          child: Text('最近会话',
                              style: TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w600)),
                        ),
                        for (final s in matchedSessions)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.chat_bubble_outline_rounded,
                                size: 17),
                            title: Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              onSelectSession(s.id);
                            },
                          ),
                      ],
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
}

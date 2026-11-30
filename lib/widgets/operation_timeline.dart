import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../models/chat_models.dart';
import '../theme/app_theme.dart';

/// Renders interleaved text segments and operation/tool/reasoning cards in exact
/// execution order (e.g., reasoning -> intermediate text -> command -> text -> tool -> final text).
class ConversationTimelineView extends StatelessWidget {
  final List<TimelineSegment> segments;
  final bool live;

  const ConversationTimelineView({
    super.key,
    required this.segments,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();

    final mdStyle = MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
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
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < segments.length; i++)
          if (segments[i].isOperation)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OperationCard(
                operation: segments[i].operation!,
                live: live,
              ),
            )
          else if (segments[i].text.trim().isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == segments.length - 1 ? 0 : 10,
              ),
              child: MarkdownBody(
                data: live && i == segments.length - 1
                    ? '${segments[i].text}▍'
                    : segments[i].text,
                selectable: !live,
                styleSheet: mdStyle,
              ),
            ),
      ],
    );
  }
}

class OperationTimeline extends StatelessWidget {
  final List<OperationRecordItem> operations;
  final bool live;

  const OperationTimeline({
    super.key,
    required this.operations,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    if (operations.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final op in operations)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _OperationCard(operation: op, live: live),
          ),
      ],
    );
  }
}

class _OperationCard extends StatefulWidget {
  final OperationRecordItem operation;
  final bool live;

  const _OperationCard({
    required this.operation,
    required this.live,
  });

  @override
  State<_OperationCard> createState() => _OperationCardState();
}

class _OperationCardState extends State<_OperationCard> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.live &&
        (widget.operation.isRunning ||
            widget.operation.isPendingApproval ||
            widget.operation.isReasoning);
  }

  @override
  void didUpdateWidget(covariant _OperationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.live &&
        widget.operation.isPendingApproval &&
        !oldWidget.operation.isPendingApproval) {
      _expanded = true;
    }
  }

  IconData _iconFor(OperationRecordItem op) {
    if (op.isReasoning) return Icons.psychology_outlined;
    if (op.isCommand) return Icons.terminal_rounded;
    if (op.path.isNotEmpty) return Icons.description_outlined;
    return Icons.build_circle_outlined;
  }

  Color _accentFor(OperationRecordItem op) {
    if (op.isPendingApproval) return AppTheme.warningAmber;
    if (op.isFailed) return AppTheme.dangerRed;
    if (op.isReasoning) return AppTheme.accentViolet;
    if (op.isRunning) return AppTheme.primarySeed;
    return AppTheme.successGreen;
  }

  String _statusLabel(OperationRecordItem op) {
    if (op.isPendingApproval) return '待审批';
    if (op.isFailed) return '失败';
    if (op.isRunning) return '执行中';
    if (op.status == 'cancelled') return '已取消';
    return '完成';
  }

  String _headerTitle(OperationRecordItem op) {
    if (op.isReasoning) return '思考过程';
    if (op.isCommand) {
      return op.title.isNotEmpty && op.title != 'tool_call'
          ? '命令执行 · ${op.title}'
          : '命令执行';
    }
    return op.title.isNotEmpty ? op.title : op.type;
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.operation;
    final accent = _accentFor(op);
    final hasBody = op.command.isNotEmpty ||
        op.outputText.isNotEmpty ||
        op.inputText.isNotEmpty ||
        op.error.isNotEmpty;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: op.isPendingApproval
              ? AppTheme.warningAmber.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: hasBody ? () => setState(() => _expanded = !_expanded) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  if (op.isRunning)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    )
                  else
                    Icon(_iconFor(op), size: 16, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _headerTitle(op),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (op.command.isNotEmpty && !_expanded)
                          Text(
                            '\$ ${op.command}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          )
                        else if (op.path.isNotEmpty && !_expanded)
                          Text(
                            op.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _statusLabel(op),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                  if (hasBody) ...[
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: Colors.white54,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_expanded && hasBody)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (op.command.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF070A12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        '\$ ${op.command}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: Colors.greenAccent,
                        ),
                      ),
                    ),
                  if (!op.isReasoning &&
                      op.command.isEmpty &&
                      op.inputText.isNotEmpty)
                    _CodeSection(
                      label: '参数 / Input',
                      text: op.inputText,
                    ),
                  if (op.outputText.isNotEmpty)
                    _CodeSection(
                      label: op.isReasoning ? null : '输出 / Output',
                      text: op.outputText,
                      monospace: !op.isReasoning,
                    ),
                  if (op.error.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.dangerRed.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        op.error,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: Colors.redAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CodeSection extends StatelessWidget {
  final String? label;
  final String text;
  final bool monospace;

  const _CodeSection({
    this.label,
    required this.text,
    this.monospace = true,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = text.length > 4000
        ? '${text.substring(0, 4000)}\n...(已截断，完整内容见会话详情)'
        : text;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                label!,
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
            ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF070A12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              trimmed,
              style: TextStyle(
                fontFamily: monospace ? 'monospace' : null,
                fontSize: monospace ? 11.5 : 12.5,
                height: 1.4,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PendingApprovalBar extends StatelessWidget {
  final List<PendingApprovalTask> tasks;
  final bool Function(String taskId) isDeciding;
  final void Function(String taskId, bool approved) onDecide;

  const PendingApprovalBar({
    super.key,
    required this.tasks,
    required this.isDeciding,
    required this.onDecide,
  });

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D),
        border: Border(
          top: BorderSide(
            color: AppTheme.warningAmber.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final task in tasks)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.warningAmber.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.warningAmber.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          task.sandboxEscalation
                              ? '请求沙箱外权限审批 · ${task.action}'
                              : '需要权限审批 · ${task.action}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.warningAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (task.reason.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      task.reason,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  if (task.payloadPreview.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF070A12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        task.command.isNotEmpty
                            ? '\$ ${task.command}'
                            : task.payloadPreview,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isDeciding(task.id)
                              ? null
                              : () => onDecide(task.id, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.dangerRed,
                            side: BorderSide(
                              color: AppTheme.dangerRed.withValues(alpha: 0.55),
                            ),
                          ),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          label: const Text('拒绝'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: isDeciding(task.id)
                              ? null
                              : () => onDecide(task.id, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.successGreen,
                            foregroundColor: Colors.black,
                          ),
                          icon: isDeciding(task.id)
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.black,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 17),
                          label: const Text(
                            '允许执行',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

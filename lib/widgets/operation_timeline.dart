import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../models/chat_models.dart';
import '../theme/app_theme.dart';
import 'tap_scale.dart';

/// Renders interleaved text segments and compact vertical-rail operation rows
/// in exact execution order (e.g., command -> thinking -> text -> tool -> final text).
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
      p: const TextStyle(
        fontSize: 15,
        height: 1.6,
        color: Color(0xFFE6E9F2),
      ),
      listBullet: const TextStyle(
        fontSize: 15,
        color: Color(0xFFD0D5E4),
      ),
      code: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 13,
        color: Color(0xFFD6DCED),
        backgroundColor: Color(0xFF232838),
      ),
      codeblockDecoration: BoxDecoration(
        color: const Color(0xFF1A1E2B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
    );

    // Group consecutive operation segments so they share one sleek vertical left rail.
    final widgets = <Widget>[];
    var i = 0;
    while (i < segments.length) {
      if (segments[i].isOperation) {
        final ops = <OperationRecordItem>[];
        while (i < segments.length && segments[i].isOperation) {
          ops.add(segments[i].operation!);
          i++;
        }
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OperationTimeline(operations: ops, live: live),
          ),
        );
      } else {
        final seg = segments[i];
        final isLast = i == segments.length - 1;
        if (seg.text.trim().isNotEmpty) {
          widgets.add(
            Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: MarkdownBody(
                data: live && isLast ? '${seg.text}▍' : seg.text,
                selectable: !live,
                styleSheet: mdStyle,
              ),
            ),
          );
        }
        i++;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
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
    return Container(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: Colors.white.withValues(alpha: 0.10),
            width: 1.2,
          ),
        ),
      ),
      padding: const EdgeInsets.only(left: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final op in operations)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: _CompactOperationRow(operation: op, live: live),
            ),
        ],
      ),
    );
  }
}

class _CompactOperationRow extends StatefulWidget {
  final OperationRecordItem operation;
  final bool live;

  const _CompactOperationRow({
    required this.operation,
    required this.live,
  });

  @override
  State<_CompactOperationRow> createState() => _CompactOperationRowState();
}

class _CompactOperationRowState extends State<_CompactOperationRow> {
  late bool _expanded;
  bool _userToggled = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.live &&
        (widget.operation.isRunning || widget.operation.isPendingApproval);
  }

  @override
  void didUpdateWidget(covariant _CompactOperationRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_userToggled) return;
    final wasActive =
        oldWidget.operation.isRunning || oldWidget.operation.isPendingApproval;
    final isActive =
        widget.operation.isRunning || widget.operation.isPendingApproval;
    if (widget.live && isActive && !wasActive) {
      _expanded = true;
    } else if (wasActive && !isActive) {
      // Automatically collapse once tool call / command finishes executing.
      _expanded = false;
    }
  }

  IconData _iconFor(OperationRecordItem op) {
    if (op.isReasoning) return Icons.hub_outlined;
    if (op.isCommand) return Icons.terminal_rounded;
    if (op.path.isNotEmpty) return Icons.description_outlined;
    return Icons.assignment_outlined;
  }

  Color _iconBgFor(OperationRecordItem op) {
    if (op.isPendingApproval) {
      return AppTheme.warningAmber.withValues(alpha: 0.18);
    }
    if (op.isReasoning) {
      return const Color(0xFF4F5BD5).withValues(alpha: 0.25);
    }
    return Colors.white.withValues(alpha: 0.08);
  }

  Color _iconFgFor(OperationRecordItem op) {
    if (op.isPendingApproval) return AppTheme.warningAmber;
    if (op.isReasoning) return const Color(0xFF93A3FF);
    if (op.isFailed) return AppTheme.dangerRed;
    return const Color(0xFFC4CAD8);
  }

  String _primaryLabel(OperationRecordItem op) {
    if (op.isReasoning) return '思考';
    if (op.isCommand) return '运行';
    return op.title.isNotEmpty ? op.title : op.type;
  }

  String _previewSnippet(OperationRecordItem op) {
    if (op.isReasoning) {
      return op.outputText.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    if (op.command.isNotEmpty) {
      return op.command.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    if (op.path.isNotEmpty) {
      return op.path;
    }
    if (op.inputText.isNotEmpty) {
      return op.inputText.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.operation;
    final preview = _previewSnippet(op);
    final hasBody = op.command.isNotEmpty ||
        op.outputText.isNotEmpty ||
        op.inputText.isNotEmpty ||
        op.error.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TapScale(
          borderRadius: BorderRadius.circular(10),
          scaleDown: 0.98,
          onTap: hasBody
              ? () => setState(() {
                    _userToggled = true;
                    _expanded = !_expanded;
                  })
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                // Compact rounded square icon badge
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: _iconBgFor(op),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Center(
                    child: op.isRunning
                        ? SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: _iconFgFor(op),
                            ),
                          )
                        : Icon(
                            _iconFor(op),
                            size: 14,
                            color: _iconFgFor(op),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                // Primary label + middot + faded preview snippet
                Expanded(
                  child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      style: const TextStyle(fontSize: 13.5),
                      children: [
                        TextSpan(
                          text: _primaryLabel(op),
                          style: const TextStyle(
                            color: Color(0xFFDCE1EE),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (preview.isNotEmpty) ...[
                          TextSpan(
                            text: ' · ',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          TextSpan(
                            text: preview,
                            style: TextStyle(
                              fontFamily: op.isCommand ? 'monospace' : null,
                              fontSize: op.isCommand ? 12.5 : 13,
                              color: Colors.white.withValues(alpha: 0.48),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (op.isPendingApproval)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.warningAmber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '待审批',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.warningAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else if (op.isFailed)
                  const Text(
                    '-1',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: AppTheme.dangerRed,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else if (hasBody)
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.42),
                    ),
                  ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: (_expanded && hasBody)
              ? Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(left: 34, top: 4, bottom: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1F2E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (op.command.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: SelectableText(
                            '\$ ${op.command}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppTheme.successGreen,
                            ),
                          ),
                        ),
                      if (!op.isReasoning &&
                          op.command.isEmpty &&
                          op.inputText.isNotEmpty)
                        _CodeSection(label: '输入', text: op.inputText),
                      if (op.outputText.isNotEmpty)
                        _CodeSection(
                          label: op.isReasoning ? null : '输出',
                          text: op.outputText,
                          monospace: !op.isReasoning,
                        ),
                      if (op.error.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: SelectableText(
                            op.error,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              color: AppTheme.dangerRed,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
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
        ? '${text.substring(0, 4000)}\n...(已截断)'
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
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ),
          SelectableText(
            trimmed,
            style: TextStyle(
              fontFamily: monospace ? 'monospace' : null,
              fontSize: monospace ? 11.5 : 13,
              height: 1.45,
              color: Colors.white.withValues(alpha: 0.78),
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
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final task in tasks)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF232736),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppTheme.warningAmber.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 17,
                        color: AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          task.sandboxEscalation
                              ? '请求沙箱外权限审批 · ${task.action}'
                              : '需要权限审批 · ${task.action}',
                          style: const TextStyle(
                            fontSize: 13,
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
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                  if (task.payloadPreview.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF151824),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        task.command.isNotEmpty
                            ? '\$ ${task.command}'
                            : task.payloadPreview,
                        maxLines: 3,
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
                        child: PressScaleWrapper(
                          enabled: !isDeciding(task.id),
                          child: OutlinedButton.icon(
                            onPressed: isDeciding(task.id)
                                ? null
                                : () => onDecide(task.id, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.dangerRed,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              side: BorderSide(
                                color:
                                    AppTheme.dangerRed.withValues(alpha: 0.5),
                              ),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: const Text('拒绝'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PressScaleWrapper(
                          enabled: !isDeciding(task.id),
                          child: FilledButton.icon(
                            onPressed: isDeciding(task.id)
                                ? null
                                : () => onDecide(task.id, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.successGreen,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            icon: isDeciding(task.id)
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded, size: 16),
                            label: const Text(
                              '允许执行',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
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

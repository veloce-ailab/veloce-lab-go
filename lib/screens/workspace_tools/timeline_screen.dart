import 'dart:convert';

import 'package:flutter/material.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native Execution Timeline (`chat-timeline`).
class TimelineScreen extends StatefulWidget {
  final ChatController chatController;

  const TimelineScreen({super.key, required this.chatController});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  SessionTimelineData? _data;
  bool _loading = true;
  String? _error;
  String _selectedRunId = '';

  String get _sessionId => widget.chatController.activeSession?.id ?? '';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_sessionId.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data =
          await widget.chatController.api.fetchSessionTimeline(_sessionId);
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showRawInspector(TimelineEntryItem entry) {
    final pretty = const JsonEncoder.withIndent('  ').convert(entry.raw);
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
                  Expanded(
                    child: Text(
                      '${entry.kind.toUpperCase()} · ${entry.name}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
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
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  pretty,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final entries = (d?.entries ?? const <TimelineEntryItem>[])
        .where((e) => _selectedRunId.isEmpty || e.runId == _selectedRunId)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('执行时间线'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sessionId.isEmpty
              ? const Center(child: Text('请先打开一个会话'))
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(_error!,
                            style: const TextStyle(color: AppTheme.dangerRed)),
                      ),
                    )
                  : Column(
                      children: [
                        if (d != null && d.runs.isNotEmpty)
                          SizedBox(
                            height: 46,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              children: [
                                ChoiceChip(
                                  label: Text('全部 (${d.runs.length})'),
                                  selected: _selectedRunId.isEmpty,
                                  onSelected: (_) =>
                                      setState(() => _selectedRunId = ''),
                                ),
                                const SizedBox(width: 6),
                                for (var i = 0; i < d.runs.length; i++) ...[
                                  ChoiceChip(
                                    label: Text(
                                      'Run #${i + 1} (${d.runs[i].status})',
                                    ),
                                    selected: _selectedRunId == d.runs[i].id,
                                    onSelected: (_) => setState(
                                        () => _selectedRunId = d.runs[i].id),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ],
                            ),
                          ),
                        Expanded(
                          child: entries.isEmpty
                              ? const Center(child: Text('暂无时间线事件'))
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: entries.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 6),
                                  itemBuilder: (_, i) {
                                    final e = entries[i];
                                    final isLlm = e.kind == 'llm';
                                    final color = isLlm
                                        ? AppTheme.accentViolet
                                        : AppTheme.primarySeed;
                                    return Card(
                                      child: ListTile(
                                        dense: true,
                                        leading: CircleAvatar(
                                          radius: 15,
                                          backgroundColor:
                                              color.withValues(alpha: 0.18),
                                          child: Icon(
                                            isLlm
                                                ? Icons.auto_awesome_rounded
                                                : Icons.build_outlined,
                                            size: 16,
                                            color: color,
                                          ),
                                        ),
                                        title: Text(
                                          'R${e.round} · ${e.name.isNotEmpty ? e.name : e.kind}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          '${e.status} · ${e.durationMs}ms'
                                          '${(e.inputTokens + e.outputTokens) > 0 ? " · Token ${e.inputTokens}/${e.outputTokens}" : ""}',
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        trailing: const Icon(
                                            Icons.data_object_rounded,
                                            size: 18),
                                        onTap: () => _showRawInspector(e),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
    );
  }
}

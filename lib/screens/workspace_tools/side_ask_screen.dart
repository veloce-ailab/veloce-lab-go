import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native Side-Ask panel (`chat-side-ask`): independent no-tool chat sharing
/// the main session's model & live execution status.
class SideAskScreen extends StatefulWidget {
  final ChatController chatController;

  const SideAskScreen({super.key, required this.chatController});

  @override
  State<SideAskScreen> createState() => _SideAskScreenState();
}

class _SideAskScreenState extends State<SideAskScreen> {
  final List<Map<String, String>> _messages = [];
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  SideAskStatusSnapshot? _status;
  bool _streaming = false;
  String _streamingReply = '';
  String? _error;

  String get _sessionId => widget.chatController.activeSession?.id ?? '';

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    if (_sessionId.isEmpty) return;
    try {
      final snap =
          await widget.chatController.api.fetchSideAskStatus(_sessionId);
      if (mounted) setState(() => _status = snap);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _streaming || _sessionId.isEmpty) return;
    _inputCtrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _streaming = true;
      _streamingReply = '';
      _error = null;
    });
    try {
      await for (final ev in widget.chatController.api.streamSideAsk(
        sessionId: _sessionId,
        messages: _messages,
        model: widget.chatController.selectedModel,
      )) {
        if (!mounted) break;
        if (ev.event == 'status' && ev.data['status'] is Map) {
          setState(() {
            _status = SideAskStatusSnapshot.fromJson(
              Map<String, dynamic>.from(ev.data['status'] as Map),
            );
          });
        } else if (ev.event == 'delta') {
          setState(() {
            _streamingReply += (ev.data['delta'] ?? '').toString();
          });
        } else if (ev.event == 'done') {
          final finalContent =
              (ev.data['content'] ?? _streamingReply).toString();
          setState(() {
            _messages.add({'role': 'assistant', 'content': finalContent});
            _streamingReply = '';
          });
        } else if (ev.event == 'error') {
          setState(() => _error = (ev.data['error'] ?? '请求失败').toString());
        }
      }
      if (mounted && _streamingReply.isNotEmpty) {
        setState(() {
          _messages.add({'role': 'assistant', 'content': _streamingReply});
          _streamingReply = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _streaming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('侧边快问 (Side-Ask)'),
        actions: [
          IconButton(
            tooltip: '刷新主会话状态',
            onPressed: _loadStatus,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: '清空记录',
            onPressed: () => setState(() {
              _messages.clear();
              _error = null;
            }),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_status != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.primarySeed.withValues(alpha: 0.10),
              child: Text(
                '主会话：${_status!.title} · 状态: ${_status!.runStatus}'
                '${_status!.latestActivity.isNotEmpty ? " · ${_status!.latestActivity}" : ""}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(_error!,
                  style: const TextStyle(color: AppTheme.dangerRed)),
            ),
          Expanded(
            child: _sessionId.isEmpty
                ? const Center(child: Text('请先打开一个主会话'))
                : ListView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (_messages.isEmpty && !_streaming)
                        const Padding(
                          padding: EdgeInsets.only(top: 48),
                          child: Center(
                            child: Text(
                              '在这里可以随时向模型提问，不会打断主会话运行，也不会触发工具调用。',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      for (final m in _messages)
                        Align(
                          alignment: m['role'] == 'user'
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: m['role'] == 'user'
                                ? AppTheme.primarySeed.withValues(alpha: 0.18)
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: m['role'] == 'user'
                                  ? SelectableText(m['content'] ?? '')
                                  : MarkdownBody(
                                      data: m['content'] ?? '',
                                      selectable: true,
                                    ),
                            ),
                          ),
                        ),
                      if (_streaming)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: _streamingReply.isEmpty
                                ? const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                      SizedBox(width: 8),
                                      Text('思考中...'),
                                    ],
                                  )
                                : MarkdownBody(data: _streamingReply),
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: '输入侧边快问...',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _streaming ? null : _send,
                    icon: const Icon(Icons.send_rounded, size: 18),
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

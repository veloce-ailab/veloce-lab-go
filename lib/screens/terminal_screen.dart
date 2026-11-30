import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/instance_controller.dart';

class TerminalScreen extends StatefulWidget {
  final InstanceController controller;

  const TerminalScreen({
    super.key,
    required this.controller,
  });

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final TextEditingController _cmdCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  String _streamFilter = 'all';
  bool _autoScroll = true;

  static const _quickCommands = [
    'node -v && yarn -v',
    'git status',
    'ps aux',
    'df -h',
    'ls -la /opt/veloce-lab',
  ];

  @override
  void dispose() {
    _cmdCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _runCommand([String? preset]) async {
    final cmd = (preset ?? _cmdCtrl.text).trim();
    if (cmd.isEmpty) return;
    if (preset == null) {
      _cmdCtrl.clear();
    }
    await widget.controller.execCommand(cmd);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final logs = widget.controller.logs.where((e) {
          if (_streamFilter == 'all') return true;
          return e.stream == _streamFilter;
        }).toList();

        if (_autoScroll) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollCtrl.hasClients) {
              _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
            }
          });
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('PRoot 控制台 & 日志'),
            actions: [
              IconButton(
                tooltip: _autoScroll ? '已开启自动滚动' : '已暂停自动滚动',
                onPressed: () => setState(() => _autoScroll = !_autoScroll),
                icon: Icon(
                  _autoScroll
                      ? Icons.vertical_align_bottom_rounded
                      : Icons.pause_circle_outline_rounded,
                ),
              ),
              IconButton(
                tooltip: '复制全部日志',
                onPressed: () {
                  final text = logs.map((e) => e.line).join('\n');
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已复制日志到剪贴板')),
                  );
                },
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: '清空日志',
                onPressed: widget.controller.clearLogs,
                icon: const Icon(Icons.delete_sweep_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              // Filter & quick command strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    for (final item in const [
                      ('all', '全部'),
                      ('stdout', 'STDOUT'),
                      ('stderr', 'STDERR'),
                      ('system', '系统'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(item.$2, style: const TextStyle(fontSize: 12)),
                          selected: _streamFilter == item.$1,
                          onSelected: (_) =>
                              setState(() => _streamFilter = item.$1),
                        ),
                      ),
                    const VerticalDivider(width: 14),
                    for (final cmd in _quickCommands)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(
                            cmd,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                            ),
                          ),
                          onPressed: widget.controller.isExecutingCommand
                              ? null
                              : () => _runCommand(cmd),
                        ),
                      ),
                  ],
                ),
              ),

              // Terminal log output
              Expanded(
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF070A12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: logs.isEmpty
                      ? const Center(
                          child: Text(
                            '暂无输出。可直接在下方输入命令在 PRoot Ubuntu 环境中执行。',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: Colors.white38,
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          itemCount: logs.length,
                          itemBuilder: (context, index) {
                            final entry = logs[index];
                            final color = entry.stream == 'stderr'
                                ? Colors.redAccent
                                : entry.stream == 'system'
                                    ? Colors.lightBlueAccent
                                    : const Color(0xFFD8DEE9);
                            return SelectableText(
                              entry.line,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.35,
                                color: color,
                              ),
                            );
                          },
                        ),
                ),
              ),

              // Interactive PRoot command input
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cmdCtrl,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                        decoration: const InputDecoration(
                          prefixText: 'root@proot:/opt/veloce-lab# ',
                          prefixStyle: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: Colors.greenAccent,
                          ),
                          hintText: '输入 Linux 命令...',
                          isDense: true,
                        ),
                        onSubmitted: (_) => _runCommand(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: widget.controller.isExecutingCommand
                          ? null
                          : () => _runCommand(),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(52, 46),
                        padding: EdgeInsets.zero,
                      ),
                      child: widget.controller.isExecutingCommand
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

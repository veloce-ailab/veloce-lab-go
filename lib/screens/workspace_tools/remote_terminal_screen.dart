import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Remote Connector Terminal (`chat-terminal`) + Quick SSH Manager (`ssh`).
class RemoteTerminalAndSshScreen extends StatefulWidget {
  final ChatController chatController;
  final int initialTab; // 0 = remote terminal, 1 = SSH

  const RemoteTerminalAndSshScreen({
    super.key,
    required this.chatController,
    this.initialTab = 0,
  });

  @override
  State<RemoteTerminalAndSshScreen> createState() =>
      _RemoteTerminalAndSshScreenState();
}

class _RemoteTerminalAndSshScreenState extends State<RemoteTerminalAndSshScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Remote PTY state
  late final Terminal _terminal;
  String _terminalId = '';
  int _offset = 0;
  bool _alive = false;
  bool _connectingTerm = false;
  String? _termError;
  bool _disposed = false;

  // SSH state
  List<SshConnectionItem> _sshConns = const [];
  bool _loadingSsh = false;
  String? _sshError;
  String _selectedSshId = '';
  final _sshCmdCtrl = TextEditingController();
  bool _runningSshCmd = false;
  String _sshLastOutput = '';

  String get _deviceId => widget.chatController.effectiveDeviceId;
  String get _wsPath => widget.chatController.effectiveWorkspacePath;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _terminal = Terminal(maxLines: 4000);
    _terminal.onOutput = (data) {
      if (_terminalId.isNotEmpty && _alive) {
        unawaited(widget.chatController.api
            .sendRemoteTerminalInput(
              deviceId: _deviceId,
              terminalId: _terminalId,
              text: data,
            )
            .catchError((_) {}));
      }
    };
    _terminal.onResize = (cols, rows, _, __) {
      if (_terminalId.isNotEmpty && _alive) {
        unawaited(widget.chatController.api
            .resizeRemoteTerminal(
              deviceId: _deviceId,
              terminalId: _terminalId,
              cols: cols,
              rows: rows,
            )
            .catchError((_) {}));
      }
    };
    _refreshSsh();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_terminalId.isNotEmpty) {
      unawaited(widget.chatController.api
          .closeRemoteTerminal(deviceId: _deviceId, terminalId: _terminalId)
          .catchError((_) {}));
    }
    _tabCtrl.dispose();
    _sshCmdCtrl.dispose();
    super.dispose();
  }

  Future<void> _openRemoteTerm() async {
    if (_deviceId.isEmpty) {
      setState(() => _termError = '当前未绑定在线执行设备 (Connector)');
      return;
    }
    setState(() {
      _connectingTerm = true;
      _termError = null;
    });
    try {
      final res = await widget.chatController.api.openRemoteTerminal(
        deviceId: _deviceId,
        workspacePath: _wsPath,
      );
      if (!mounted) return;
      _terminalId = (res['terminal_id'] ?? '').toString();
      _offset = (res['offset'] as num?)?.toInt() ?? 0;
      _alive = _terminalId.isNotEmpty;
      setState(() {});
      unawaited(_pollLoop());
    } catch (e) {
      if (mounted) setState(() => _termError = e.toString());
    } finally {
      if (mounted) setState(() => _connectingTerm = false);
    }
  }

  Future<void> _pollLoop() async {
    while (!_disposed && _alive && _terminalId.isNotEmpty) {
      try {
        final res = await widget.chatController.api.pollRemoteTerminalOutput(
          deviceId: _deviceId,
          terminalId: _terminalId,
          offset: _offset,
        );
        if (_disposed) break;
        final b64 = (res['data'] ?? '').toString();
        if (b64.isNotEmpty) {
          final bytes = base64Decode(b64);
          _terminal.write(utf8.decode(bytes, allowMalformed: true));
        }
        _offset = (res['offset'] as num?)?.toInt() ?? _offset;
        final stillAlive = res['alive'] != false;
        if (!stillAlive) {
          _alive = false;
          if (mounted) setState(() {});
          break;
        }
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  Future<void> _refreshSsh() async {
    setState(() {
      _loadingSsh = true;
      _sshError = null;
    });
    try {
      final list = await widget.chatController.api.fetchSshConnections();
      if (!mounted) return;
      setState(() {
        _sshConns = list;
        if (_selectedSshId.isEmpty && list.isNotEmpty) {
          _selectedSshId = list.first.id;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _sshError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingSsh = false);
    }
  }

  Future<void> _showConnectSshDialog() async {
    final hostCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '22');
    final userCtrl = TextEditingController(text: 'root');
    final passCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final labelCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建 SSH 连接'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: '标签（可选）'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: hostCtrl,
                decoration: const InputDecoration(labelText: '主机地址 (Host)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: '用户名'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '端口'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '密码（或下方填私钥）'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: keyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '私钥 PEM（可选）'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('连接'),
          ),
        ],
      ),
    );
    if (ok == true && hostCtrl.text.trim().isNotEmpty) {
      try {
        final created = await widget.chatController.api.connectSsh(
          host: hostCtrl.text.trim(),
          port: int.tryParse(portCtrl.text.trim()) ?? 22,
          username: userCtrl.text.trim(),
          password: passCtrl.text,
          privateKey: keyCtrl.text,
          label: labelCtrl.text.trim(),
        );
        _selectedSshId = created.id;
        await _refreshSsh();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('SSH 连接失败: $e')));
        }
      }
    }
    hostCtrl.dispose();
    portCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
    keyCtrl.dispose();
    labelCtrl.dispose();
  }

  Future<void> _execSsh() async {
    final cmd = _sshCmdCtrl.text.trim();
    if (cmd.isEmpty || _selectedSshId.isEmpty) return;
    setState(() => _runningSshCmd = true);
    try {
      final res = await widget.chatController.api
          .execSshCommand(_selectedSshId, command: cmd);
      final out = (res['stdout'] ?? '').toString();
      final err = (res['stderr'] ?? '').toString();
      setState(() {
        _sshLastOutput = [
          '\$ $cmd (exit ${res['exit_code']})',
          if (out.isNotEmpty) out,
          if (err.isNotEmpty) 'STDERR:\n$err',
        ].join('\n');
      });
      _sshCmdCtrl.clear();
      await _refreshSsh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('执行失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _runningSshCmd = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('远端终端 & SSH'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            const Tab(text: '设备终端'),
            Tab(text: 'SSH (${_sshConns.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          // Tab 0: Remote Connector PTY
          Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _alive
                            ? '已连接终端 ($_terminalId)'
                            : '设备: ${_deviceId.isEmpty ? "未绑定" : _deviceId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: _connectingTerm ? null : _openRemoteTerm,
                      child: Text(_alive ? '重连' : '启动终端'),
                    ),
                  ],
                ),
              ),
              if (_termError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(_termError!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                ),
              Expanded(
                child: _terminalId.isEmpty
                    ? const Center(child: Text('点击右上角「启动终端」连接所选设备的 Shell'))
                    : TerminalView(_terminal),
              ),
            ],
          ),
          // Tab 1: SSH Manager
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _showConnectSshDialog,
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建 SSH 连接'),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: _refreshSsh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
              if (_sshError != null)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(_sshError!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                ),
              Expanded(
                child: _loadingSsh
                    ? const Center(child: CircularProgressIndicator())
                    : _sshConns.isEmpty
                        ? const Center(child: Text('暂无活跃 SSH 连接'))
                        : ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                              for (final c in _sshConns)
                                Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: _selectedSshId == c.id
                                      ? AppTheme.primarySeed
                                          .withValues(alpha: 0.14)
                                      : null,
                                  child: ListTile(
                                    title: Text(c.displayName),
                                    subtitle: Text(
                                      '${c.status} · cwd: ${c.cwd} · 命令 ${c.commandCount}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: IconButton(
                                      tooltip: '断开连接',
                                      icon: const Icon(Icons.link_off_rounded,
                                          color: AppTheme.dangerRed),
                                      onPressed: () async {
                                        await widget.chatController.api
                                            .disconnectSsh(c.id);
                                        await _refreshSsh();
                                      },
                                    ),
                                    onTap: () =>
                                        setState(() => _selectedSshId = c.id),
                                  ),
                                ),
                              if (_sshLastOutput.isNotEmpty)
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: SelectableText(
                                      _sshLastOutput,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
              ),
              if (_selectedSshId.isNotEmpty)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _sshCmdCtrl,
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: '在选中的 SSH 会话中执行命令...',
                            ),
                            onSubmitted: (_) => _execSsh(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _runningSshCmd ? null : _execSsh,
                          child: const Text('执行'),
                        ),
                      ],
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

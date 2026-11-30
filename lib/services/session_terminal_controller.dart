import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import 'instance_controller.dart';
import 'proot_channel.dart';

class _TerminalStringSink implements Sink<String> {
  final Terminal terminal;
  _TerminalStringSink(this.terminal);

  @override
  void add(String data) {
    terminal.write(data);
  }

  @override
  void close() {}
}

class TerminalTabSession {
  final String id;
  String title;
  final String workDir;
  final Terminal terminal;
  final TerminalController controller;
  final ScrollController scrollController;
  final ByteConversionSink utf8Sink;
  bool exited;
  int? exitCode;

  TerminalTabSession({
    required this.id,
    required this.title,
    required this.workDir,
    required this.terminal,
    required this.controller,
    required this.scrollController,
    required this.utf8Sink,
    this.exited = false,
    this.exitCode,
  });

  String get workspaceLabel {
    final parts = workDir.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? 'workspace' : parts.last;
  }

  void disposeLocalUi() {
    utf8Sink.close();
    controller.dispose();
    scrollController.dispose();
  }
}

/// Manages persistent multi-tab PTY terminal sessions across the whole app
/// lifecycle. Leaving [SessionTerminalScreen] keeps all shells and processes
/// alive in the background.
class SessionTerminalController extends ChangeNotifier {
  final ProotChannel _channel = ProotChannel();
  final List<TerminalTabSession> _tabs = [];

  String? _activeTabId;
  int _nextId = 1;
  bool _ctrlArmed = false;
  bool _altArmed = false;
  StreamSubscription<Map<String, dynamic>>? _ptySub;

  SessionTerminalController() {
    _ptySub = _channel.ptyEventStream().listen(_onPtyEvent);
  }

  List<TerminalTabSession> get tabs => List.unmodifiable(_tabs);
  String? get activeTabId => _activeTabId;
  bool get ctrlArmed => _ctrlArmed;
  bool get altArmed => _altArmed;

  TerminalTabSession? get activeTab {
    if (_tabs.isEmpty) return null;
    for (final t in _tabs) {
      if (t.id == _activeTabId) return t;
    }
    return _tabs.first;
  }

  int get aliveTabCount => _tabs.where((t) => !t.exited).length;

  void _onPtyEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    final id = event['sessionId'] as String?;
    if (id == null) return;

    final idx = _tabs.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    final tab = _tabs[idx];

    if (type == 'data') {
      final raw = event['data'];
      if (raw is Uint8List && raw.isNotEmpty) {
        tab.utf8Sink.add(raw);
      } else if (raw is List<int> && raw.isNotEmpty) {
        tab.utf8Sink.add(Uint8List.fromList(raw));
      }
    } else if (type == 'exit') {
      final code = (event['exitCode'] as num?)?.toInt();
      tab.exited = true;
      tab.exitCode = code;
      tab.terminal.write('\r\n\x1b[90m[终端进程已退出 (exitCode=$code)]\x1b[0m\r\n');
      notifyListeners();
    }
  }

  void toggleCtrl() {
    _ctrlArmed = !_ctrlArmed;
    notifyListeners();
  }

  void toggleAlt() {
    _altArmed = !_altArmed;
    notifyListeners();
  }

  void clearModifiers() {
    if (_ctrlArmed || _altArmed) {
      _ctrlArmed = false;
      _altArmed = false;
      notifyListeners();
    }
  }

  Future<TerminalTabSession> ensureTabOpen({
    required String workDir,
    required InstanceController instanceController,
  }) async {
    if (_tabs.isNotEmpty) {
      return activeTab!;
    }
    return createTab(
      workDir: workDir,
      instanceController: instanceController,
    );
  }

  Future<TerminalTabSession> createTab({
    required String workDir,
    required InstanceController instanceController,
    String title = 'bash',
  }) async {
    final id = 'pty_${_nextId++}_${DateTime.now().millisecondsSinceEpoch}';
    final effectiveWorkDir =
        workDir.trim().isEmpty ? '/root/workspace' : workDir.trim();

    late final TerminalTabSession tab;
    final terminal = Terminal(
      maxLines: 10000,
      onOutput: (data) => _handleTerminalOutput(id, data),
      onResize: (w, h, pw, ph) {
        _channel.ptyResize(id, h, w);
      },
    );

    final utf8Sink =
        const Utf8Decoder(allowMalformed: true).startChunkedConversion(
      _TerminalStringSink(terminal),
    );

    tab = TerminalTabSession(
      id: id,
      title: title,
      workDir: effectiveWorkDir,
      terminal: terminal,
      controller: TerminalController(),
      scrollController: ScrollController(),
      utf8Sink: utf8Sink,
    );

    _tabs.add(tab);
    _activeTabId = id;
    notifyListeners();

    if (!_channel.isSupportedPlatform) {
      tab.exited = true;
      terminal.write('\x1b[33m当前非 Android 设备，仅可预览终端界面。\x1b[0m\r\n');
      notifyListeners();
      return tab;
    }

    if (!instanceController.snapshot.rootfsInstalled) {
      tab.exited = true;
      terminal.write('\x1b[33m容器环境尚未安装完成，请先初始化 Ubuntu 环境。\x1b[0m\r\n');
      notifyListeners();
      return tab;
    }

    try {
      await _channel.ptyCreate(
        sessionId: id,
        workDir: effectiveWorkDir,
        bindSdcard: instanceController.config.bindSdcard,
        useProotCompat: instanceController.config.useProotCompat,
        rows: terminal.viewHeight > 0 ? terminal.viewHeight : 24,
        cols: terminal.viewWidth > 0 ? terminal.viewWidth : 80,
      );
    } catch (e) {
      tab.exited = true;
      terminal.write('\x1b[31m启动终端会话失败: $e\x1b[0m\r\n');
      notifyListeners();
    }
    return tab;
  }

  void _handleTerminalOutput(String sessionId, String data) {
    if (data.isEmpty) return;

    String payload = data;
    if ((_ctrlArmed || _altArmed) && !data.startsWith('\x1b')) {
      final ctrlWasArmed = _ctrlArmed;
      final altWasArmed = _altArmed;
      _ctrlArmed = false;
      _altArmed = false;
      notifyListeners();

      final runes = data.runes.toList();
      if (runes.isNotEmpty) {
        final transformed = StringBuffer();
        var first = runes.first;
        if (ctrlWasArmed) {
          first = _applyCtrlToRune(first);
        }
        if (altWasArmed) {
          transformed.writeCharCode(0x1b);
        }
        transformed.writeCharCode(first);
        for (var i = 1; i < runes.length; i++) {
          transformed.writeCharCode(runes[i]);
        }
        payload = transformed.toString();
      }
    }

    _channel.ptyWrite(sessionId, Uint8List.fromList(utf8.encode(payload)));
  }

  int _applyCtrlToRune(int code) {
    if (code >= 97 && code <= 122) {
      // 'a'..'z' -> Ctrl+A..Z (1..26)
      return code - 96;
    }
    if (code >= 64 && code <= 95) {
      // '@'..'_' -> 0..31
      return code - 64;
    }
    if (code == 32) return 0; // Space -> NUL
    if (code == 47) return 31; // '/' -> Ctrl+_ (0x1f)
    return code;
  }

  void selectTab(String id) {
    if (_activeTabId == id) return;
    if (_tabs.any((t) => t.id == id)) {
      _activeTabId = id;
      notifyListeners();
    }
  }

  void renameTab(String id, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final idx = _tabs.indexWhere((t) => t.id == id);
    if (idx >= 0) {
      _tabs[idx].title = trimmed;
      notifyListeners();
    }
  }

  void sendRawInput(String id, String seq) {
    if (seq.isEmpty) return;
    _channel.ptyWrite(id, Uint8List.fromList(utf8.encode(seq)));
  }

  Future<void> closeTab(String id) async {
    final idx = _tabs.indexWhere((t) => t.id == id);
    if (idx < 0) return;

    final removed = _tabs.removeAt(idx);
    await _channel.ptyClose(removed.id);
    removed.disposeLocalUi();

    if (_activeTabId == id) {
      if (_tabs.isEmpty) {
        _activeTabId = null;
      } else {
        final nextIdx = idx.clamp(0, _tabs.length - 1);
        _activeTabId = _tabs[nextIdx].id;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ptySub?.cancel();
    for (final t in _tabs) {
      unawaited(_channel.ptyClose(t.id));
      t.disposeLocalUi();
    }
    _tabs.clear();
    super.dispose();
  }
}

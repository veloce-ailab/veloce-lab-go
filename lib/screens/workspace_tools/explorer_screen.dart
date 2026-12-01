import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native workspace File Explorer (`explorer`) + Generated Files (`chat-files`).
class ExplorerScreen extends StatefulWidget {
  final ChatController chatController;
  final ValueChanged<String>? onInsertPathToChat;

  const ExplorerScreen({
    super.key,
    required this.chatController,
    this.onInsertPathToChat,
  });

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  String _currentPath = '';
  List<ExplorerEntry> _entries = const [];
  List<ExplorerEntry>? _searchResults;
  bool _loading = false;
  String? _error;
  final _searchCtrl = TextEditingController();

  String get _wsPath => widget.chatController.effectiveWorkspacePath;
  String get _deviceId => widget.chatController.effectiveDeviceId;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadDir('');
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDir(String path) async {
    setState(() {
      _loading = true;
      _error = null;
      _searchResults = null;
    });
    try {
      final res = await widget.chatController.api.fetchExplorerList(
        workspacePath: _wsPath,
        deviceId: _deviceId,
        path: path,
      );
      if (!mounted) return;
      final sorted = List<ExplorerEntry>.from(res.entries)
        ..sort((a, b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      setState(() {
        _currentPath = res.path;
        _entries = sorted;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runSearch(String q) async {
    final trimmed = q.trim();
    if (trimmed.length < 2) {
      setState(() => _searchResults = null);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.chatController.api.searchExplorerFiles(
        workspacePath: _wsPath,
        deviceId: _deviceId,
        query: trimmed,
      );
      if (!mounted) return;
      setState(() => _searchResults = res.entries);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goUp() {
    if (_currentPath.isEmpty || _currentPath == _wsPath || _currentPath == '/') {
      return;
    }
    final normalized = _currentPath.endsWith('/')
        ? _currentPath.substring(0, _currentPath.length - 1)
        : _currentPath;
    final idx = normalized.lastIndexOf('/');
    final parent = idx <= 0 ? '' : normalized.substring(0, idx);
    _loadDir(parent);
  }

  Future<void> _openFile(String path, String name) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ExplorerFileEditorPage(
          chatController: widget.chatController,
          workspacePath: _wsPath,
          deviceId: _deviceId,
          filePath: path,
          fileName: name,
          onInsertPath: widget.onInsertPathToChat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final generated = widget.chatController.generatedFiles;
    final displayList = _searchResults ?? _entries;

    return Scaffold(
      appBar: AppBar(
        title: const Text('工作区文件'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            const Tab(text: '项目文件'),
            Tab(text: '生成文件 (${generated.length})'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () => _loadDir(_currentPath),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回上级',
                      onPressed: _goUp,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                    ),
                    Expanded(
                      child: Text(
                        _currentPath.isEmpty ? _wsPath : _currentPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    hintText: '搜索文件（至少 2 个字符）',
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchResults = null);
                            },
                          )
                        : null,
                  ),
                  onSubmitted: _runSearch,
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : displayList.isEmpty
                        ? const Center(child: Text('目录为空'))
                        : ListView.separated(
                            itemCount: displayList.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final item = displayList[i];
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  item.isDirectory
                                      ? Icons.folder_rounded
                                      : Icons.description_outlined,
                                  color: item.isDirectory
                                      ? AppTheme.warningAmber
                                      : AppTheme.primarySeed,
                                ),
                                title: Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: _searchResults != null
                                    ? Text(item.path,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11))
                                    : null,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (!item.isDirectory && item.size > 0)
                                      Text(
                                        '${(item.size / 1024).toStringAsFixed(1)} KB',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    if (widget.onInsertPathToChat != null)
                                      IconButton(
                                        tooltip: '引用到对话',
                                        icon: const Icon(
                                            Icons.add_comment_outlined,
                                            size: 18),
                                        onPressed: () {
                                          widget.onInsertPathToChat!(item.path);
                                          Navigator.of(context).pop();
                                        },
                                      ),
                                  ],
                                ),
                                onTap: () {
                                  if (item.isDirectory) {
                                    _loadDir(item.path);
                                  } else {
                                    _openFile(item.path, item.name);
                                  }
                                },
                              );
                            },
                          ),
              ),
            ],
          ),
          // Generated files tab
          generated.isEmpty
              ? const Center(child: Text('当前会话尚无助理报告的生成文件'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: generated.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final f = generated[i];
                    return Card(
                      child: ListTile(
                        leading: Icon(Icons.insert_drive_file_outlined,
                            color: AppTheme.primarySeed),
                        title: Text(f.name),
                        subtitle: Text(
                          f.description.isNotEmpty
                              ? '${f.description}\n${f.path}'
                              : f.path,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          tooltip: '复制路径',
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: f.path));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已复制文件路径')),
                            );
                          },
                        ),
                        onTap: () => _openFile(f.path, f.name),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }
}

class _ExplorerFileEditorPage extends StatefulWidget {
  final ChatController chatController;
  final String workspacePath;
  final String deviceId;
  final String filePath;
  final String fileName;
  final ValueChanged<String>? onInsertPath;

  const _ExplorerFileEditorPage({
    required this.chatController,
    required this.workspacePath,
    required this.deviceId,
    required this.filePath,
    required this.fileName,
    this.onInsertPath,
  });

  @override
  State<_ExplorerFileEditorPage> createState() =>
      _ExplorerFileEditorPageState();
}

class _ExplorerFileEditorPageState extends State<_ExplorerFileEditorPage> {
  final _ctrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.chatController.api.readExplorerFile(
        workspacePath: widget.workspacePath,
        deviceId: widget.deviceId,
        path: widget.filePath,
      );
      if (!mounted) return;
      _ctrl.text = res.content;
    } catch (e) {
      if (!mounted) return;
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.chatController.api.writeExplorerFile(
        workspacePath: widget.workspacePath,
        deviceId: widget.deviceId,
        path: widget.filePath,
        content: _ctrl.text,
      );
      if (!mounted) return;
      setState(() => _editing = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('文件已保存')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.fileName),
        actions: [
          if (widget.onInsertPath != null)
            IconButton(
              tooltip: '引用路径到对话',
              onPressed: () {
                widget.onInsertPath!(widget.filePath);
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.add_comment_outlined),
            ),
          if (!_editing)
            IconButton(
              tooltip: '编辑',
              onPressed: _loading ? null : () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined),
            )
          else
            IconButton(
              tooltip: '保存',
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error!,
                        style: const TextStyle(color: AppTheme.dangerRed)),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _ctrl,
                    readOnly: !_editing,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      filled: false,
                    ),
                  ),
                ),
    );
  }
}

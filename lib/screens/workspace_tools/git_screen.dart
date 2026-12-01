import 'package:flutter/material.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native Git Source Control (`chat-git`).
class GitScreen extends StatefulWidget {
  final ChatController chatController;

  const GitScreen({super.key, required this.chatController});

  @override
  State<GitScreen> createState() => _GitScreenState();
}

class _GitScreenState extends State<GitScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  GitStatusData? _status;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final _commitCtrl = TextEditingController();

  String get _wsPath => widget.chatController.effectiveWorkspacePath;
  String get _deviceId => widget.chatController.effectiveDeviceId;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _refresh();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _commitCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.chatController.api.fetchGitStatus(
        deviceId: _deviceId,
        workspacePath: _wsPath,
      );
      if (!mounted) return;
      setState(() => _status = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(String action, {String? path, String? message}) async {
    setState(() => _busy = true);
    try {
      await widget.chatController.api.runGitAction(
        deviceId: _deviceId,
        workspacePath: _wsPath,
        action: action,
        path: path,
        message: message,
        approvalMode:
            widget.chatController.activeSession?.connectorApprovalMode,
      );
      if (action == 'commit' || action == 'commit_push') {
        _commitCtrl.clear();
      }
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Git $action 完成')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Git 操作失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showBranchDialog() async {
    final branches = _status?.branches ?? const <String>[];
    final newBranchCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('切换或新建分支',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: newBranchCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: '新分支名称...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      final name = newBranchCtrl.text.trim();
                      if (name.isEmpty) return;
                      Navigator.of(ctx).pop();
                      _runAction('create_branch', path: name);
                    },
                    child: const Text('新建'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final b in branches)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.call_split_rounded,
                        size: 18,
                        color: b == _status?.currentBranch
                            ? AppTheme.primarySeed
                            : null,
                      ),
                      title: Text(b),
                      trailing: b == _status?.currentBranch
                          ? Icon(Icons.check_rounded,
                              color: AppTheme.primarySeed)
                          : null,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        if (b != _status?.currentBranch) {
                          _runAction('checkout', path: b);
                        }
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    newBranchCtrl.dispose();
  }

  void _showDiffSheet(String title, String diffText) {
    final lines = diffText.split('\n');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13.5,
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
              child: diffText.trim().isEmpty
                  ? const Center(child: Text('无 Diff 内容'))
                  : ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.all(10),
                      itemCount: lines.length,
                      itemBuilder: (_, i) {
                        final l = lines[i];
                        Color? bg;
                        Color? fg;
                        if (l.startsWith('+') && !l.startsWith('+++')) {
                          bg = AppTheme.successGreen.withValues(alpha: 0.14);
                          fg = AppTheme.successGreen;
                        } else if (l.startsWith('-') && !l.startsWith('---')) {
                          bg = AppTheme.dangerRed.withValues(alpha: 0.14);
                          fg = AppTheme.dangerRed;
                        } else if (l.startsWith('@@')) {
                          fg = const Color(0xFF60A5FA);
                        }
                        return Container(
                          color: bg,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          child: Text(
                            l,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              color: fg,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Git 源代码管理'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '变更 (${s?.changedFiles ?? 0})'),
            Tab(text: '提交历史 (${s?.commits.length ?? 0})'),
          ],
        ),
        actions: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: '刷新',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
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
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        // Branch & remote toolbar
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ActionChip(
                                      avatar: Icon(Icons.call_split_rounded,
                                          size: 16,
                                          color: AppTheme.primarySeed),
                                      label: Text(
                                        s?.currentBranch.isNotEmpty == true
                                            ? s!.currentBranch
                                            : 'HEAD',
                                      ),
                                      onPressed: _showBranchDialog,
                                    ),
                                    const SizedBox(width: 8),
                                    if ((s?.ahead ?? 0) > 0)
                                      Text('↑${s!.ahead} ',
                                          style: const TextStyle(
                                              color: AppTheme.successGreen,
                                              fontSize: 12)),
                                    if ((s?.behind ?? 0) > 0)
                                      Text('↓${s!.behind}',
                                          style: const TextStyle(
                                              color: AppTheme.warningAmber,
                                              fontSize: 12)),
                                    const Spacer(),
                                    Text(
                                      '+${s?.additions ?? 0} / -${s?.deletions ?? 0}',
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('fetch'),
                                      child: const Text('Fetch'),
                                    ),
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('pull'),
                                      child: const Text('Pull'),
                                    ),
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('push'),
                                      child: const Text('Push'),
                                    ),
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('stash'),
                                      child: const Text('Stash'),
                                    ),
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('stash_pop'),
                                      child: const Text('Pop'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Commit box
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                TextField(
                                  controller: _commitCtrl,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '输入 Commit 提交信息...',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('stage'),
                                      child: const Text('全部暂存'),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _runAction('unstage'),
                                      child: const Text('全部取消'),
                                    ),
                                    const Spacer(),
                                    FilledButton(
                                      onPressed: _busy
                                          ? null
                                          : () {
                                              if (_commitCtrl.text
                                                  .trim()
                                                  .isEmpty) {
                                                return;
                                              }
                                              _runAction('commit',
                                                  message:
                                                      _commitCtrl.text.trim());
                                            },
                                      child: const Text('Commit'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (s == null || s.files.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(child: Text('工作区干净，没有未提交更改')),
                          )
                        else
                          for (final f in s.files)
                            Card(
                              margin: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  f.path,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12.5,
                                  ),
                                ),
                                subtitle: Text(
                                  '${f.staged ? "已暂存 " : ""}${f.unstaged ? "未暂存 " : ""}+${f.additions} -${f.deletions}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (f.unstaged)
                                      IconButton(
                                        tooltip: '暂存',
                                        icon: const Icon(Icons.add_rounded,
                                            size: 18,
                                            color: AppTheme.successGreen),
                                        onPressed: _busy
                                            ? null
                                            : () => _runAction('stage',
                                                path: f.path),
                                      ),
                                    if (f.staged)
                                      IconButton(
                                        tooltip: '取消暂存',
                                        icon: const Icon(Icons.remove_rounded,
                                            size: 18,
                                            color: AppTheme.warningAmber),
                                        onPressed: _busy
                                            ? null
                                            : () => _runAction('unstage',
                                                path: f.path),
                                      ),
                                  ],
                                ),
                                onTap: () => _showDiffSheet(
                                  f.path,
                                  f.diff.isNotEmpty ? f.diff : f.stagedDiff,
                                ),
                              ),
                            ),
                      ],
                    ),
                    // Commits tab
                    s == null || s.commits.isEmpty
                        ? const Center(child: Text('暂无提交记录'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: s.commits.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final c = s.commits[i];
                              return Card(
                                child: ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: c.isHead
                                        ? AppTheme.primarySeed
                                        : Colors.white12,
                                    child: Text(
                                      c.shortHash.isNotEmpty
                                          ? c.shortHash.substring(0, 2)
                                          : '•',
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  ),
                                  title: Text(c.subject,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                    '${c.shortHash} · ${c.author} · ${c.date}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              );
                            },
                          ),
                  ],
                ),
    );
  }
}

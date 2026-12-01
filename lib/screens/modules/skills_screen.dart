import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Skills & Skill Packages management (`skill`).
class SkillsScreen extends StatefulWidget {
  final ChatController chatController;

  const SkillsScreen({super.key, required this.chatController});

  @override
  State<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends State<SkillsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _skills = const [];
  List<Map<String, dynamic>> _packages = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.chatController.api.fetchSkillDetails(),
        widget.chatController.api.fetchSkillPackages().catchError(
            (_) => const <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        setState(() {
          _skills = results[0];
          _packages = results[1];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editSkill([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final descCtrl = TextEditingController(
        text: (existing?['description'] ?? '').toString());
    final contentCtrl = TextEditingController();
    bool enabled = existing?['enabled'] != false;

    if (existing != null) {
      try {
        final detail = await widget.chatController.api
            .fetchSkillContent(existing['id'].toString());
        contentCtrl.text = (detail['content'] ?? '').toString();
      } catch (_) {
        contentCtrl.text = (existing['content'] ?? '').toString();
      }
    }
    if (!mounted) {
      nameCtrl.dispose();
      descCtrl.dispose();
      contentCtrl.dispose();
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建技能' : '编辑技能 (SKILL.md)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '技能名称'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: '简介'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
                ),
                TextField(
                  controller: contentCtrl,
                  maxLines: 10,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'SKILL.md 内容',
                    alignLabelWithHint: true,
                  ),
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
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        if (existing == null) {
          await widget.chatController.api.createSkill(
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
            content: contentCtrl.text,
            enabled: enabled,
          );
        } else {
          await widget.chatController.api.updateSkill(
            existing['id'].toString(),
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
            content: contentCtrl.text,
            enabled: enabled,
          );
        }
        await _load();
        await widget.chatController.syncAll();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    descCtrl.dispose();
    contentCtrl.dispose();
  }

  Future<void> _uploadPackage() async {
    final res = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['zip', 'tgz', 'gz'],
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) return;
    try {
      await widget.chatController.api
          .uploadSkillPackage(name: f.name, bytes: bytes);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('技能包已安装')));
      }
      await _load();
      await widget.chatController.syncAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('安装技能包失败: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('技能管理'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '技能 (${_skills.length})'),
            Tab(text: '技能包 (${_packages.length})'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新工作区技能',
            onPressed: () async {
              try {
                await widget.chatController.api.refreshWorkspaceSkills();
                await _load();
              } catch (_) {}
            },
            icon: const Icon(Icons.sync_rounded),
          ),
          IconButton(
            tooltip: '上传技能包',
            onPressed: _uploadPackage,
            icon: const Icon(Icons.upload_file_rounded),
          ),
          IconButton(
            tooltip: '新建技能',
            onPressed: () => _editSkill(),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                )
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _skills.isEmpty
                        ? const Center(child: Text('暂无技能'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _skills.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final s = _skills[i];
                              return Card(
                                child: ListTile(
                                  leading: Icon(Icons.auto_fix_high_rounded,
                                      color: AppTheme.primarySeed),
                                  title: Text((s['name'] ?? 'Skill').toString()),
                                  subtitle: Text(
                                    (s['description'] ?? '').toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.dangerRed),
                                    onPressed: () async {
                                      await widget.chatController.api
                                          .deleteSkill(s['id'].toString());
                                      await _load();
                                      await widget.chatController.syncAll();
                                    },
                                  ),
                                  onTap: () => _editSkill(s),
                                ),
                              );
                            },
                          ),
                    _packages.isEmpty
                        ? const Center(child: Text('暂无技能包，可点击右上角上传 zip/tgz'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _packages.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final p = _packages[i];
                              final children = p['skills'] is List
                                  ? (p['skills'] as List).length
                                  : 0;
                              return Card(
                                child: ListTile(
                                  leading:
                                      const Icon(Icons.inventory_2_outlined),
                                  title: Text(
                                      (p['name'] ?? p['source_name'] ?? 'Package')
                                          .toString()),
                                  subtitle: Text('包含 $children 个技能'),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.dangerRed),
                                    onPressed: () async {
                                      await widget.chatController.api
                                          .deleteSkillPackage(
                                              p['id'].toString());
                                      await _load();
                                      await widget.chatController.syncAll();
                                    },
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

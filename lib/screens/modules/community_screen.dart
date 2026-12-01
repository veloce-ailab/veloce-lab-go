import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Community browser (`community`): Characters, Knowledge Bases, Skills.
class CommunityScreen extends StatefulWidget {
  final ChatController chatController;

  const CommunityScreen({super.key, required this.chatController});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  final Map<String, List<Map<String, dynamic>>> _items = {
    'characters': const [],
    'knowledge-bases': const [],
    'skills': const [],
  };
  bool _loading = true;
  String? _error;

  static const _kinds = ['characters', 'knowledge-bases', 'skills'];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging) _loadCurrent();
    });
    _loadCurrent();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _currentKind => _kinds[_tabCtrl.index];

  Future<void> _loadCurrent() async {
    final kind = _currentKind;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.chatController.api
          .fetchCommunityItems(kind, query: _searchCtrl.text);
      if (mounted) setState(() => _items[kind] = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _importItem(String kind, Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    try {
      if (kind == 'characters') {
        await widget.chatController.api.postJson('/api/user/advanced-chat/agents', {
          'name': (item['name'] ?? item['title'] ?? '社区角色').toString(),
          'prompt': (item['prompt'] ?? item['system_prompt'] ?? item['description'] ?? '').toString(),
          'default_model': '',
          'user_channel_id': 0,
          'stream': false,
          'skill_ids': const [],
          'mcp_server_ids': const [],
          'knowledge_base_ids': const [],
          'preset_messages': item['preset_messages'] is List
              ? item['preset_messages']
              : const [],
        });
      } else if (kind == 'knowledge-bases') {
        await widget.chatController.api.importCommunityKnowledgeBase(id);
      } else if (kind == 'skills') {
        await widget.chatController.api.importCommunitySkill(id);
      }
      await widget.chatController.syncAll();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已导入到本地')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('导入失败: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _items[_currentKind] ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('社区'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: '角色 / 提示词'),
            Tab(text: '知识库'),
            Tab(text: '技能'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: '搜索社区内容...',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: _loadCurrent,
                ),
              ),
              onSubmitted: (_) => _loadCurrent(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(_error!,
                              style:
                                  const TextStyle(color: AppTheme.dangerRed)),
                        ),
                      )
                    : list.isEmpty
                        ? const Center(child: Text('暂无社区内容'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final item = list[i];
                              final name = (item['name'] ??
                                      item['title'] ??
                                      'Untitled')
                                  .toString();
                              final desc =
                                  (item['description'] ?? item['summary'] ?? '')
                                      .toString();
                              return Card(
                                child: ListTile(
                                  title: Text(name),
                                  subtitle: desc.isNotEmpty
                                      ? Text(desc,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis)
                                      : null,
                                  trailing: FilledButton.tonal(
                                    onPressed: () =>
                                        _importItem(_currentKind, item),
                                    child: const Text('导入'),
                                  ),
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

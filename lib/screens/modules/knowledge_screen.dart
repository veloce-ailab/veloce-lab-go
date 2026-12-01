import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Knowledge Base management (`knowledge`).
class KnowledgeScreen extends StatefulWidget {
  final ChatController chatController;

  const KnowledgeScreen({super.key, required this.chatController});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  List<Map<String, dynamic>> _bases = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.chatController.api.fetchKnowledgeBaseDetails();
      if (mounted) setState(() => _bases = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateOrEditDialog([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final descCtrl = TextEditingController(
        text: (existing?['description'] ?? '').toString());
    final modelCtrl = TextEditingController(
        text: (existing?['embedding_model_name'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? '新建知识库' : '编辑知识库'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '名称'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '描述（可选）'),
              ),
              if (existing == null) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Embedding 模型（可选）',
                    hintText: '例如 text-embedding-3-small',
                  ),
                ),
              ],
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
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        if (existing == null) {
          await widget.chatController.api.createKnowledgeBase(
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
            embeddingModelName: modelCtrl.text.trim(),
          );
        } else {
          await widget.chatController.api.updateKnowledgeBase(
            existing['id'].toString(),
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
          );
        }
        await _load();
        await widget.chatController.syncAll();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('操作失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    descCtrl.dispose();
    modelCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('知识库'),
        actions: [
          IconButton(
            tooltip: '新建知识库',
            onPressed: () => _showCreateOrEditDialog(),
            icon: const Icon(Icons.add_rounded),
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _bases.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('暂无知识库，点击右上角「+」创建')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _bases.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final kb = _bases[i];
                            final id = (kb['id'] ?? '').toString();
                            final name = (kb['name'] ?? 'Knowledge').toString();
                            final desc = (kb['description'] ?? '').toString();
                            final count = kb['document_count'] ?? 0;
                            final vectorized = kb['vectorized'] == true;
                            return Card(
                              child: ListTile(
                                leading: Icon(Icons.menu_book_outlined,
                                    color: AppTheme.primarySeed),
                                title: Text(name),
                                subtitle: Text(
                                  '${desc.isNotEmpty ? "$desc · " : ""}$count 篇文档'
                                  '${vectorized ? " · 已向量化" : ""}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'edit') {
                                      await _showCreateOrEditDialog(kb);
                                    } else if (v == 'vectorize') {
                                      try {
                                        await widget.chatController.api
                                            .vectorizeKnowledgeBase(id);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(const SnackBar(
                                                  content: Text('向量化完成')));
                                        }
                                        await _load();
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(SnackBar(
                                                  content: Text('向量化失败: $e')));
                                        }
                                      }
                                    } else if (v == 'delete') {
                                      await widget.chatController.api
                                          .deleteKnowledgeBase(id);
                                      await _load();
                                      await widget.chatController.syncAll();
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'edit', child: Text('编辑')),
                                    PopupMenuItem(
                                        value: 'vectorize',
                                        child: Text('重新向量化')),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('删除',
                                          style: TextStyle(
                                              color: AppTheme.dangerRed)),
                                    ),
                                  ],
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => _KnowledgeDocsPage(
                                      chatController: widget.chatController,
                                      kbId: id,
                                      kbName: name,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

class _KnowledgeDocsPage extends StatefulWidget {
  final ChatController chatController;
  final String kbId;
  final String kbName;

  const _KnowledgeDocsPage({
    required this.chatController,
    required this.kbId,
    required this.kbName,
  });

  @override
  State<_KnowledgeDocsPage> createState() => _KnowledgeDocsPageState();
}

class _KnowledgeDocsPageState extends State<_KnowledgeDocsPage> {
  List<Map<String, dynamic>> _docs = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.chatController.api
          .fetchKnowledgeDocuments(widget.kbId);
      if (mounted) setState(() => _docs = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createOrEditDoc([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final contentCtrl = TextEditingController();
    if (existing != null) {
      try {
        final detail = await widget.chatController.api
            .fetchKnowledgeDocumentContent(
                widget.kbId, existing['id'].toString());
        contentCtrl.text = (detail['content'] ?? '').toString();
      } catch (_) {}
    }
    if (!mounted) {
      nameCtrl.dispose();
      contentCtrl.dispose();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? '新建文本文档' : '编辑文档'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '文档名称'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contentCtrl,
                maxLines: 8,
                decoration: const InputDecoration(labelText: '文档内容'),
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
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        if (existing == null) {
          await widget.chatController.api.createKnowledgeTextDocument(
            widget.kbId,
            name: nameCtrl.text.trim(),
            content: contentCtrl.text,
          );
        } else {
          await widget.chatController.api.updateKnowledgeDocumentContent(
            widget.kbId,
            existing['id'].toString(),
            name: nameCtrl.text.trim(),
            content: contentCtrl.text,
          );
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    nameCtrl.dispose();
    contentCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.kbName),
        actions: [
          IconButton(
            tooltip: '新建文档',
            onPressed: () => _createOrEditDoc(),
            icon: const Icon(Icons.note_add_outlined),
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
              : _docs.isEmpty
                  ? const Center(child: Text('暂无文档，点击右上角添加'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final doc = _docs[i];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.article_outlined),
                            title: Text((doc['name'] ?? 'Document').toString()),
                            subtitle: Text(
                              '状态: ${doc['embedding_status'] ?? "unknown"} · ${doc['chunk_count'] ?? 0} chunks',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: AppTheme.dangerRed),
                              onPressed: () async {
                                await widget.chatController.api
                                    .deleteKnowledgeDocument(
                                        widget.kbId, doc['id'].toString());
                                await _load();
                              },
                            ),
                            onTap: () => _createOrEditDoc(doc),
                          ),
                        );
                      },
                    ),
    );
  }
}

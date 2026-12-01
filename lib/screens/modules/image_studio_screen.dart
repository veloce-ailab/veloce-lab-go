import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';
import '../../widgets/chat_enhancements.dart';
import 'file_library_screen.dart';

/// Native Image Generation Studio (`image` / `/chat/images`).
class ImageStudioScreen extends StatefulWidget {
  final ChatController chatController;

  const ImageStudioScreen({super.key, required this.chatController});

  @override
  State<ImageStudioScreen> createState() => _ImageStudioScreenState();
}

class _ImageStudioScreenState extends State<ImageStudioScreen> {
  final _promptCtrl = TextEditingController();
  final _negCtrl = TextEditingController();
  String _selectedModel = '';
  int? _selectedChannelId;
  String _size = '1024x1024';
  int _count = 1;
  UploadedFileItem? _referenceFile;

  List<Map<String, dynamic>> _tasks = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _selectedChannelId = widget.chatController.selectedChannelId;
    _selectedModel = widget.chatController.selectedModel;
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_tasks.any((t) =>
          t['status'] == 'queued' || t['status'] == 'running')) {
        unawaited(_load(silent: true));
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _promptCtrl.dispose();
    _negCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await widget.chatController.api.fetchImageTasks();
      if (mounted) setState(() => _tasks = list);
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    final prompt = _promptCtrl.text.trim();
    if (prompt.isEmpty || _selectedModel.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写提示词并选择模型')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await widget.chatController.api.createImageTask(
        prompt: prompt,
        negativePrompt: _negCtrl.text.trim(),
        model: _selectedModel,
        channelId: _selectedChannelId,
        size: _size,
        count: _count,
        referenceFileId: _referenceFile?.id ?? '',
      );
      _promptCtrl.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('创建生成任务失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = widget.chatController.availableModelsForSelectedChannel;
    if (_selectedModel.isEmpty && models.isNotEmpty) {
      _selectedModel = models.first;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('图片生成工作室'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _promptCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: '提示词 (Prompt)',
                      hintText: '描述你想生成的画面...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _negCtrl,
                    decoration: const InputDecoration(
                      labelText: '反向提示词（可选）',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (models.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue:
                          models.contains(_selectedModel) ? _selectedModel : null,
                      decoration: const InputDecoration(
                        labelText: '生成模型',
                        isDense: true,
                      ),
                      items: models
                          .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(m, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedModel = v);
                      },
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _size,
                          decoration: const InputDecoration(
                            labelText: '尺寸',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: '1024x1024', child: Text('1024x1024')),
                            DropdownMenuItem(
                                value: '1024x1536', child: Text('1024x1536')),
                            DropdownMenuItem(
                                value: '1536x1024', child: Text('1536x1024')),
                            DropdownMenuItem(
                                value: '512x512', child: Text('512x512')),
                          ],
                          onChanged: (v) =>
                              setState(() => _size = v ?? '1024x1024'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _count,
                          decoration: const InputDecoration(
                            labelText: '数量',
                            isDense: true,
                          ),
                          items: const [1, 2, 4]
                              .map((n) => DropdownMenuItem(
                                    value: n,
                                    child: Text('$n 张'),
                                  ))
                              .toList(),
                          onChanged: (v) => setState(() => _count = v ?? 1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await Navigator.of(context)
                              .push<UploadedFileItem>(
                            MaterialPageRoute(
                              builder: (_) => FileLibraryScreen(
                                chatController: widget.chatController,
                                pickMode: true,
                              ),
                            ),
                          );
                          if (picked != null && mounted) {
                            setState(() => _referenceFile = picked);
                          }
                        },
                        icon: const Icon(Icons.photo_library_outlined, size: 17),
                        label: Text(_referenceFile == null
                            ? '选择参考图'
                            : _referenceFile!.name),
                      ),
                      if (_referenceFile != null)
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setState(() => _referenceFile = null),
                        ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _generate,
                        icon: _submitting
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome_rounded, size: 17),
                        label: const Text('生成图片'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(_error!,
                  style: const TextStyle(color: AppTheme.dangerRed)),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('暂无图片生成记录')),
            )
          else
            for (final t in _tasks) _buildTaskCard(t),
        ],
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> t) {
    final status = (t['status'] ?? '').toString();
    final files = (t['files'] is List)
        ? (t['files'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (t['prompt'] ?? '').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (status != 'running')
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 18, color: AppTheme.dangerRed),
                    onPressed: () async {
                      await widget.chatController.api
                          .deleteImageTask(t['id'].toString());
                      await _load();
                    },
                  ),
              ],
            ),
            Text(
              '${t['model'] ?? ""} · $status · ${t['size'] ?? ""}',
              style: const TextStyle(fontSize: 11.5),
            ),
            if ((t['error_message'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  t['error_message'].toString(),
                  style:
                      const TextStyle(color: AppTheme.dangerRed, fontSize: 12),
                ),
              ),
            if (files.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in files)
                    ChatImageThumbnail(
                      imageUrl: widget.chatController.api
                          .fileDownloadUrl((f['id'] ?? '').toString()),
                      headers: widget.chatController.api.authHeaders(),
                      name: (f['name'] ?? 'image').toString(),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

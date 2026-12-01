import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';
import '../../widgets/chat_enhancements.dart';

/// Native Personal File Library (`/chat/files`).
/// When [pickMode] is true (e.g. from `/files` slash command or Image Studio),
/// tapping a file returns its [UploadedFileItem] via `Navigator.pop`.
class FileLibraryScreen extends StatefulWidget {
  final ChatController chatController;
  final bool pickMode;

  const FileLibraryScreen({
    super.key,
    required this.chatController,
    this.pickMode = false,
  });

  @override
  State<FileLibraryScreen> createState() => _FileLibraryScreenState();
}

class _FileLibraryScreenState extends State<FileLibraryScreen> {
  List<Map<String, dynamic>> _files = const [];
  bool _loading = true;
  bool _uploading = false;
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
      final list = await widget.chatController.api.fetchFileLibrary();
      if (mounted) setState(() => _files = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) return;
    setState(() => _uploading = true);
    try {
      await widget.chatController.api.uploadFile(
        name: f.name,
        mimeType: 'application/octet-stream',
        bytes: bytes,
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('上传失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _previewOrEdit(Map<String, dynamic> file) async {
    final id = (file['id'] ?? '').toString();
    final name = (file['name'] ?? 'file').toString();
    final type = (file['type'] ?? '').toString();
    if (type.startsWith('image/')) {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  child: Image.network(
                    widget.chatController.api.fileDownloadUrl(id),
                    headers: widget.chatController.api.authHeaders(),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: IconButton.filled(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }

    try {
      final content =
          await widget.chatController.api.fetchLibraryFileContent(id);
      if (!mounted) return;
      final ctrl =
          TextEditingController(text: (content['text'] ?? '').toString());
      final editable = content['editable'] == true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(name),
          content: SizedBox(
            width: 420,
            child: TextField(
              controller: ctrl,
              readOnly: !editable,
              maxLines: 14,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('关闭'),
            ),
            if (editable)
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('保存'),
              ),
          ],
        ),
      );
      if (ok == true) {
        await widget.chatController.api.saveLibraryFileContent(id, ctrl.text);
        await _load();
      }
      ctrl.dispose();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('无法预览该文件: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pickMode ? '从文件库选择文件' : '文件库'),
        actions: [
          if (_uploading)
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
              tooltip: '上传文件',
              onPressed: _upload,
              icon: const Icon(Icons.upload_file_rounded),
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _files.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('文件库为空')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _files.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final f = _files[i];
                            final id = (f['id'] ?? '').toString();
                            final name = (f['name'] ?? 'file').toString();
                            final type = (f['type'] ?? '').toString();
                            final size = (f['size'] as num?)?.toInt() ?? 0;
                            final isImage = type.startsWith('image/');
                            return Card(
                              child: ListTile(
                                leading: isImage
                                    ? SizedBox(
                                        width: 44,
                                        height: 44,
                                        child: ChatImageThumbnail(
                                          imageUrl: widget.chatController.api
                                              .fileDownloadUrl(id),
                                          headers: widget.chatController.api
                                              .authHeaders(),
                                          name: name,
                                        ),
                                      )
                                    : Icon(Icons.insert_drive_file_outlined,
                                        color: AppTheme.primarySeed),
                                title: Text(name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  '$type · ${(size / 1024).toStringAsFixed(1)} KB',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: widget.pickMode
                                    ? const Icon(Icons.add_circle_outline_rounded)
                                    : IconButton(
                                        icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: AppTheme.dangerRed),
                                        onPressed: () async {
                                          try {
                                            await widget.chatController.api
                                                .deleteLibraryFile(id);
                                            await _load();
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content:
                                                          Text('删除失败: $e')));
                                            }
                                          }
                                        },
                                      ),
                                onTap: () {
                                  if (widget.pickMode) {
                                    Navigator.of(context).pop(
                                      UploadedFileItem(
                                        id: id,
                                        name: name,
                                        mimeType: type,
                                        size: size,
                                      ),
                                    );
                                  } else {
                                    _previewOrEdit(f);
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

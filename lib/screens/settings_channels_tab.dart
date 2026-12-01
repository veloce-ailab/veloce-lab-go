import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../services/chat_controller.dart';
import '../services/instance_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

class SettingsChannelsTab extends StatefulWidget {
  final ChatController chatController;
  final InstanceController instanceController;

  const SettingsChannelsTab({
    super.key,
    required this.chatController,
    required this.instanceController,
  });

  @override
  State<SettingsChannelsTab> createState() => _SettingsChannelsTabState();
}

class _SettingsChannelsTabState extends State<SettingsChannelsTab> {
  List<AdminChannelItem> _channels = const [];
  List<String> _adapters = const [
    'openai',
    'openai-compatible',
    'claude',
    'gemini',
    'deepseek',
    'dashscope',
    'siliconflow',
    'moonshot',
    'xai',
    'zhipu',
  ];
  bool _loading = false;
  String? _error;
  String _search = '';
  final Set<int> _testingChannelIds = {};

  List<AdminChannelItem> get _visibleChannels {
    final needle = _search.trim().toLowerCase();
    if (needle.isEmpty) return _channels;
    return _channels
        .where((c) =>
            c.name.toLowerCase().contains(needle) ||
            c.type.toLowerCase().contains(needle) ||
            c.baseUrl.toLowerCase().contains(needle))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!widget.instanceController.httpHealthy) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.chatController.api.fetchAdminChannels(),
        widget.chatController.api
            .fetchChannelAdapters()
            .catchError((_) => _adapters),
      ]);
      if (mounted) {
        setState(() {
          _channels = results[0] as List<AdminChannelItem>;
          final adapters = results[1] as List<String>;
          if (adapters.isNotEmpty) _adapters = adapters;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showChannelEditor([AdminChannelItem? editing]) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final baseUrlCtrl = TextEditingController(text: editing?.baseUrl ?? '');
    final apiKeyCtrl = TextEditingController(text: editing?.apiKey ?? '');
    final priorityCtrl =
        TextEditingController(text: (editing?.priority ?? 1).toString());
    String selectedType = editing?.type ??
        (_adapters.contains('openai-compatible')
            ? 'openai-compatible'
            : _adapters.first);
    if (!_adapters.contains(selectedType)) {
      _adapters = [selectedType, ..._adapters];
    }
    bool enabled = editing?.enabled ?? true;
    bool obscureKey = true;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  editing == null ? '新建渠道' : '编辑渠道 · ${editing.name}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: '渠道名称',
                    hintText: '例如：OpenAI / DeepSeek / 中转站',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(labelText: '适配器类型'),
                  items: _adapters
                      .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: baseUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Base URL（可选）',
                    hintText: '例如：https://api.openai.com/v1',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: apiKeyCtrl,
                  obscureText: obscureKey,
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    suffixIcon: IconButton(
                      icon: Icon(obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined),
                      onPressed: () =>
                          setModalState(() => obscureKey = !obscureKey),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priorityCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '优先级'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('启用', style: TextStyle(fontSize: 14)),
                        value: enabled,
                        onChanged: (v) => setModalState(() => enabled = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('请填写渠道名称')),
                          );
                          return;
                        }
                        try {
                          final priority =
                              int.tryParse(priorityCtrl.text.trim()) ?? 1;
                          if (editing == null) {
                            await widget.chatController.api.createAdminChannel(
                              name: name,
                              type: selectedType,
                              baseUrl: baseUrlCtrl.text.trim(),
                              apiKey: apiKeyCtrl.text.trim(),
                              priority: priority,
                              enabled: enabled,
                            );
                          } else {
                            await widget.chatController.api.updateAdminChannel(
                              editing.id,
                              name: name,
                              type: selectedType,
                              baseUrl: baseUrlCtrl.text.trim(),
                              apiKey: apiKeyCtrl.text.trim(),
                              priority: priority,
                              enabled: enabled,
                            );
                          }
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('保存失败: $e')),
                            );
                          }
                        }
                      },
                      child: const Text('保存'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    nameCtrl.dispose();
    baseUrlCtrl.dispose();
    apiKeyCtrl.dispose();
    priorityCtrl.dispose();

    if (saved == true) {
      await _load();
      await widget.chatController.syncAll();
    }
  }

  Future<void> _confirmDelete(AdminChannelItem channel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除渠道？'),
        content: Text(
          '「${channel.name}」及其绑定的模型会被移除，使用该渠道的会话需要重新选择模型。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.chatController.api.deleteAdminChannel(channel.id);
      await _load();
      await widget.chatController.syncAll();
      if (mounted) showSettingsSnack(context, '渠道已删除');
    } catch (e) {
      if (mounted) showSettingsSnack(context, '删除失败: $e');
    }
  }

  Future<void> _openChannelModelsSheet(AdminChannelItem channel) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _ChannelModelsSheet(
        channel: channel,
        chatController: widget.chatController,
      ),
    );
    await widget.chatController.syncAll();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.instanceController.httpHealthy) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('请先启动本地 PRoot 服务端后再管理渠道与模型。'),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showChannelEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('新建渠道'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _channels.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  if (_error != null) SettingsErrorCard(message: _error!),
                  if (_channels.isNotEmpty) ...[
                    TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: const InputDecoration(
                        hintText: '搜索渠道名称、类型或地址',
                        prefixIcon: Icon(Icons.search_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '共 ${_channels.length} 个渠道 · 已启用 ${_channels.where((c) => c.enabled).length} 个',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (_channels.isEmpty && !_loading)
                    const SettingsStateView(
                      icon: Icons.hub_outlined,
                      title: '尚未配置任何上游渠道',
                      detail:
                          '点击右下角「新建渠道」添加 OpenAI / Claude / Gemini / DeepSeek 等模型渠道。',
                    )
                  else if (_visibleChannels.isEmpty)
                    const SettingsStateView(
                      icon: Icons.search_off_rounded,
                      title: '没有匹配的渠道',
                    )
                  else
                    for (final ch in _visibleChannels)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ch.name,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primarySeed
                                          .withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      ch.type,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.primarySeed,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _HealthDot(status: ch.lastHealthStatus),
                                  const SizedBox(width: 2),
                                  Switch(
                                    value: ch.enabled,
                                    onChanged: (v) async {
                                      try {
                                        await widget.chatController.api
                                            .updateAdminChannel(ch.id,
                                                enabled: v);
                                        await _load();
                                        await widget.chatController.syncAll();
                                      } catch (e) {
                                        if (context.mounted) {
                                          showSettingsSnack(
                                              context, '更新渠道失败: $e');
                                        }
                                      }
                                    },
                                  ),
                                ],
                              ),
                              if (ch.baseUrl.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    ch.baseUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.55),
                                    ),
                                  ),
                                ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ActionChip(
                                    avatar: const Icon(
                                        Icons.smart_toy_outlined,
                                        size: 16),
                                    label: const Text('管理模型',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () =>
                                        _openChannelModelsSheet(ch),
                                  ),
                                  ActionChip(
                                    avatar: const Icon(Icons.edit_outlined,
                                        size: 16),
                                    label: const Text('编辑',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () => _showChannelEditor(ch),
                                  ),
                                  ActionChip(
                                    avatar: _testingChannelIds.contains(ch.id)
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          )
                                        : const Icon(
                                            Icons.monitor_heart_outlined,
                                            size: 16),
                                    label: const Text('测活',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: _testingChannelIds.contains(ch.id)
                                        ? null
                                        : () async {
                                            setState(() =>
                                                _testingChannelIds.add(ch.id));
                                            try {
                                              final res = await widget
                                                  .chatController.api
                                                  .testChannelHealth(ch.id);
                                              final status = res[
                                                      'health_status'] ??
                                                  (res['ok'] == true
                                                      ? 'up'
                                                      : 'down');
                                              if (context.mounted) {
                                                showSettingsSnack(
                                                  context,
                                                  status == 'up'
                                                      ? '测活成功 · 上游可用'
                                                      : '测活失败 · 状态: $status',
                                                );
                                              }
                                              await _load();
                                            } catch (e) {
                                              if (context.mounted) {
                                                showSettingsSnack(
                                                    context, '测活失败: $e');
                                              }
                                              await _load();
                                            } finally {
                                              if (mounted) {
                                                setState(() => _testingChannelIds
                                                    .remove(ch.id));
                                              }
                                            }
                                          },
                                  ),
                                  ActionChip(
                                    avatar: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 16,
                                        color: AppTheme.dangerRed),
                                    label: const Text('删除',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.dangerRed)),
                                    onPressed: () => _confirmDelete(ch),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _ChannelModelsSheet extends StatefulWidget {
  final AdminChannelItem channel;
  final ChatController chatController;

  const _ChannelModelsSheet({
    required this.channel,
    required this.chatController,
  });

  @override
  State<_ChannelModelsSheet> createState() => _ChannelModelsSheetState();
}

class _ChannelModelsSheetState extends State<_ChannelModelsSheet> {
  List<ChannelModelItem> _models = const [];
  bool _loading = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _loadModels();
  }

  Future<void> _loadModels() async {
    setState(() => _loading = true);
    try {
      final list = await widget.chatController.api
          .fetchChannelModels(widget.channel.id);
      if (mounted) setState(() => _models = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addManualModel() async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动添加模型'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: '模型名称 (Model ID)',
            hintText: '例如：gpt-4o / deepseek-chat / claude-sonnet-4-5',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    final modelName = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok == true && modelName.isNotEmpty) {
      try {
        await widget.chatController.api.addChannelModel(
          channelId: widget.channel.id,
          modelName: modelName,
        );
        await _loadModels();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('添加失败: $e')),
          );
        }
      }
    }
  }

  Future<void> _syncUpstreamModels() async {
    setState(() => _syncing = true);
    try {
      final preview = await widget.chatController.api
          .previewSyncModels(widget.channel.id);
      if (!mounted) return;
      if (preview.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未能从上游拉取到模型列表，请检查 Base URL 与 API Key')),
        );
        return;
      }

      final selected = <int>{for (var i = 0; i < preview.length; i++) i};
      final apply = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text('同步模型 (${selected.length}/${preview.length})'),
            content: SizedBox(
              width: double.maxFinite,
              height: 340,
              child: ListView.builder(
                itemCount: preview.length,
                itemBuilder: (_, idx) {
                  final item = preview[idx];
                  final label = (item['upstream_model_name'] ??
                          item['model_name'] ??
                          item['name'] ??
                          item['id'] ??
                          '')
                      .toString();
                  return CheckboxListTile(
                    dense: true,
                    value: selected.contains(idx),
                    title: Text(label, style: const TextStyle(fontSize: 13)),
                    onChanged: (v) {
                      setDialogState(() {
                        if (v == true) {
                          selected.add(idx);
                        } else {
                          selected.remove(idx);
                        }
                      });
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.of(ctx).pop(true),
                child: const Text('应用同步'),
              ),
            ],
          ),
        ),
      );

      if (apply == true && selected.isNotEmpty) {
        final chosen = [for (final i in selected) preview[i]];
        await widget.chatController.api
            .applySyncModels(widget.channel.id, chosen);
        await _loadModels();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已同步 ${chosen.length} 个模型')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('同步失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${widget.channel.name} · 模型列表',
                    style: const TextStyle(
                        fontSize: 16.5, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _syncing ? null : _syncUpstreamModels,
                  icon: _syncing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 17),
                  label: const Text('从上游拉取同步'),
                ),
                OutlinedButton.icon(
                  onPressed: _addManualModel,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('手动添加模型'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _models.isEmpty
                      ? const Center(child: Text('暂无已绑定模型，请点击上方同步或手动添加'))
                      : ListView.separated(
                          itemCount: _models.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final m = _models[idx];
                            return ListTile(
                              dense: true,
                              title: Text(m.modelName),
                              subtitle: m.upstreamModelName != m.modelName
                                  ? Text(m.upstreamModelName)
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch(
                                    value: m.enabled,
                                    onChanged: (v) async {
                                      await widget.chatController.api
                                          .updateChannelModel(m.id, enabled: v);
                                      await _loadModels();
                                    },
                                  ),
                                  IconButton(
                                    iconSize: 18,
                                    onPressed: () async {
                                      await widget.chatController.api
                                          .deleteChannelModel(m.id);
                                      await _loadModels();
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: AppTheme.dangerRed,
                                    ),
                                  ),
                                ],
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
}


/// Small colour-coded health indicator for a channel card.
class _HealthDot extends StatelessWidget {
  final String status;

  const _HealthDot({required this.status});

  Color get _color {
    switch (status) {
      case 'up':
        return AppTheme.successGreen;
      case 'down':
        return AppTheme.dangerRed;
      default:
        return Colors.white38;
    }
  }

  String get _label {
    switch (status) {
      case 'up':
        return '可用';
      case 'down':
        return '不可用';
      default:
        return '未检测';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '上游状态: $_label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            _label,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

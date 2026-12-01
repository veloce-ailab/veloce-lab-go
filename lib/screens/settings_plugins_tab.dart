import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/settings_models.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Plugin management, mirroring the web console's `设置 → 插件`.
///
/// The page edits the configuration file the loader owns: a plugin is enabled
/// or disabled by its key there (`~name` means disabled), so every action first
/// saves the edited configuration and only then changes the state.
class SettingsPluginsTab extends StatefulWidget {
  final SettingsController settingsController;

  const SettingsPluginsTab({super.key, required this.settingsController});

  @override
  State<SettingsPluginsTab> createState() => _SettingsPluginsTabState();
}

class _SettingsPluginsTabState extends State<SettingsPluginsTab> {
  final _filterCtrl = TextEditingController();
  String _filter = '';
  String? _selectedName;
  String? _busyPlugin;
  String? _status;

  @override
  void initState() {
    super.initState();
    // Refreshing notifies listeners synchronously, which must not happen while
    // the first frame of this route is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.settingsController.refreshPlugins();
    });
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  ManagedPluginItem? _selected(List<ManagedPluginItem> all) {
    if (all.isEmpty) return null;
    if (_selectedName != null) {
      for (final p in all) {
        if (p.name == _selectedName) return p;
      }
    }
    return all.first;
  }

  List<ManagedPluginItem> _visible(List<ManagedPluginItem> all) {
    final needle = _filter.trim().toLowerCase();
    if (needle.isEmpty) return all;
    return all
        .where((p) =>
            p.name.toLowerCase().contains(needle) ||
            p.displayTitle.toLowerCase().contains(needle))
        .toList();
  }

  Future<void> _runAction(ManagedPluginItem plugin, String action) async {
    if (action == 'disable' && plugin.dependents.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('禁用该插件？'),
          content: Text(
            '禁用后插件会被立即卸载，依赖它的插件也会一并卸载：\n\n'
            '${plugin.dependents.join('\n')}\n\n'
            '其中可能包含设置页自身，禁用后需要手动改配置文件才能恢复。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('仍然禁用'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    setState(() {
      _busyPlugin = plugin.name;
      _status = null;
    });
    final error = await widget.settingsController.pluginAction(
      name: plugin.name,
      action: action,
    );
    if (!mounted) return;
    setState(() {
      _busyPlugin = null;
      _status = error ??
          switch (action) {
            'enable' => '${plugin.displayTitle} 已启用',
            'disable' => '${plugin.displayTitle} 已禁用',
            'reload' => '${plugin.displayTitle} 已重载',
            _ => '${plugin.displayTitle} 已保存',
          };
    });
  }

  Future<void> _saveConfig(
    ManagedPluginItem plugin,
    Map<String, dynamic> config,
  ) async {
    setState(() {
      _busyPlugin = plugin.name;
      _status = null;
    });
    final error =
        await widget.settingsController.savePluginConfig(plugin.name, config);
    if (!mounted) return;
    setState(() {
      _busyPlugin = null;
      _status = error ?? '${plugin.displayTitle} 的配置已保存';
    });
  }

  Future<void> _showInstallSheet() async {
    final nameCtrl = TextEditingController();
    List<String> versions = const [];
    String selectedVersion = 'latest';
    bool loadingVersions = false;
    bool installing = false;

    await showModalBottomSheet<void>(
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
                const Text(
                  '安装插件',
                  style:
                      TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '输入 npm 包名并选择版本。安装完成后框架会自动重启，插件以禁用状态加入列表。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '包名',
                    hintText: '@velocelab/example-plugin',
                  ),
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedVersion,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: '版本'),
                        items: [
                          const DropdownMenuItem(
                            value: 'latest',
                            child: Text('latest'),
                          ),
                          for (final v in versions)
                            DropdownMenuItem(value: v, child: Text(v)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setModalState(() => selectedVersion = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: loadingVersions ||
                              nameCtrl.text.trim().isEmpty
                          ? null
                          : () async {
                              setModalState(() => loadingVersions = true);
                              final result = await widget.settingsController
                                  .fetchPluginVersions(nameCtrl.text.trim());
                              if (!ctx.mounted) return;
                              setModalState(() {
                                loadingVersions = false;
                                versions = result?.versions ?? const [];
                                final latest = result?.distTags['latest'];
                                if (latest != null && latest.isNotEmpty) {
                                  selectedVersion = latest;
                                }
                              });
                            },
                      child: loadingVersions
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('获取版本'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: installing || nameCtrl.text.trim().isEmpty
                          ? null
                          : () async {
                              setModalState(() => installing = true);
                              final messenger = ScaffoldMessenger.maybeOf(ctx);
                              final error = await widget.settingsController
                                  .installPlugin(
                                name: nameCtrl.text.trim(),
                                version: selectedVersion,
                              );
                              if (!ctx.mounted) return;
                              setModalState(() => installing = false);
                              if (error != null) {
                                messenger?.showSnackBar(
                                  SnackBar(content: Text('安装失败: $error')),
                                );
                                return;
                              }
                              Navigator.of(ctx).pop();
                              if (!mounted) return;
                              showSettingsSnack(
                                context,
                                '已提交安装，服务端重启后可在列表中启用',
                              );
                            },
                      icon: installing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.download_rounded, size: 17),
                      label: const Text('安装'),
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
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final ctrl = widget.settingsController;
        final all = ctrl.plugins;
        final visible = _visible(all);
        final selected = _selected(visible.isEmpty ? all : visible);

        return Scaffold(
          appBar: AppBar(
            title: const Text('插件'),
            actions: [
              IconButton(
                tooltip: '安装插件',
                onPressed: _showInstallSheet,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
              IconButton(
                tooltip: '刷新插件列表',
                onPressed: ctrl.refreshPlugins,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: ctrl.refreshPlugins,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (ctrl.pluginsError != null)
                  SettingsErrorCard(message: ctrl.pluginsError!),
                if (_status != null)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    color: AppTheme.successGreen.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _status!,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppTheme.successGreen),
                      ),
                    ),
                  ),
                if (ctrl.loadingPlugins && all.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (all.isNotEmpty) ...[
                  TextField(
                    controller: _filterCtrl,
                    onChanged: (v) => setState(() => _filter = v),
                    decoration: InputDecoration(
                      hintText: '搜索插件',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _filter.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _filterCtrl.clear();
                                setState(() => _filter = '');
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '共 ${all.length} 个插件 · 已启用 ${all.where((p) => p.enabled).length} 个',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final plugin in visible)
                    _PluginTile(
                      plugin: plugin,
                      selected: selected?.name == plugin.name,
                      busy: _busyPlugin == plugin.name,
                      onTap: () => setState(() => _selectedName = plugin.name),
                    ),
                  if (visible.isEmpty)
                    const SettingsStateView(
                      icon: Icons.search_off_rounded,
                      title: '没有匹配的插件',
                    ),
                  if (selected != null) ...[
                    const SizedBox(height: 8),
                    _PluginDetail(
                      key: ValueKey(selected.name),
                      plugin: selected,
                      busy: _busyPlugin == selected.name,
                      onAction: (action) => _runAction(selected, action),
                      onSave: (config) => _saveConfig(selected, config),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PluginTile extends StatelessWidget {
  final ManagedPluginItem plugin;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  const _PluginTile({
    required this.plugin,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  Color get _statusColor {
    if (plugin.status == 'enabled') return AppTheme.successGreen;
    if (plugin.status == 'pending') return AppTheme.warningAmber;
    return Colors.white38;
  }

  String get _statusLabel {
    switch (plugin.status) {
      case 'enabled':
        return '已启用';
      case 'pending':
        return '未加载';
      default:
        return '已禁用';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? AppTheme.pillSurface : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected
              ? AppTheme.primarySeed.withValues(alpha: 0.6)
              : Colors.white.withValues(alpha: 0.07),
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: onTap,
        leading: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(Icons.extension_rounded, color: _statusColor, size: 20),
        title: Text(
          plugin.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          plugin.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: _statusColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            _statusLabel,
            style: TextStyle(fontSize: 11, color: _statusColor),
          ),
        ),
      ),
    );
  }
}

class _PluginDetail extends StatefulWidget {
  final ManagedPluginItem plugin;
  final bool busy;
  final Future<void> Function(String action) onAction;
  final Future<void> Function(Map<String, dynamic> config) onSave;

  const _PluginDetail({
    super.key,
    required this.plugin,
    required this.busy,
    required this.onAction,
    required this.onSave,
  });

  @override
  State<_PluginDetail> createState() => _PluginDetailState();
}

class _PluginDetailState extends State<_PluginDetail> {
  late Map<String, dynamic> _draft;

  @override
  void initState() {
    super.initState();
    // The draft follows the plugin and every completed action, never a
    // background refetch: an edit in progress must survive one.
    _draft = _schemaDefaults(widget.plugin.schema)
      ..addAll(widget.plugin.config);
  }

  static Map<String, dynamic> _schemaDefaults(PluginSchemaNode? schema) {
    if (schema == null) return <String, dynamic>{};
    final result = <String, dynamic>{};
    for (final entry in schema.properties.entries) {
      final node = entry.value;
      if (node.type == 'object' && node.properties.isNotEmpty) {
        final nested = _schemaDefaults(node);
        if (nested.isNotEmpty) result[entry.key] = nested;
      } else if (node.defaultValue != null) {
        result[entry.key] = node.defaultValue;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final plugin = widget.plugin;
    final schema = plugin.schema;
    return Card(
      key: ValueKey('detail-${plugin.name}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plugin.displayTitle,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        plugin.name,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !widget.busy,
                  tooltip: '插件操作',
                  onSelected: widget.onAction,
                  itemBuilder: (_) => [
                    if (!plugin.enabled)
                      const PopupMenuItem(
                        value: 'enable',
                        child: Text('启用'),
                      ),
                    if (plugin.enabled) ...[
                      const PopupMenuItem(value: 'reload', child: Text('重载')),
                      const PopupMenuItem(
                        value: 'disable',
                        child: Text(
                          '禁用',
                          style: TextStyle(color: AppTheme.dangerRed),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (plugin.provide.isNotEmpty || plugin.depend.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in plugin.depend) _Tag(label: '依赖 $d'),
                  for (final p in plugin.provide) _Tag(label: '提供 $p'),
                ],
              ),
            ],
            if (plugin.dependents.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '会随它一起卸载: ${plugin.dependents.join(', ')}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.warningAmber,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (schema == null)
              Text(
                '该插件没有导出配置 schema。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              )
            else if (schema.properties.isEmpty)
              Text(
                '该插件没有可配置项。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              )
            else ...[
              const Divider(height: 1),
              const SizedBox(height: 12),
              _SchemaFields(
                key: ValueKey('fields-${plugin.name}'),
                schema: schema,
                value: _draft,
                onChanged: (next) => setState(() => _draft = next),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (widget.busy)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed:
                        widget.busy ? null : () => widget.onSave(_draft),
                    icon: const Icon(Icons.save_rounded, size: 17),
                    label: const Text('保存配置'),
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

/// Renders one schema level the way the web console's config form does:
/// booleans as switches, enums as a picker, arrays item by item, and any
/// remaining object as raw JSON.
class _SchemaFields extends StatelessWidget {
  final PluginSchemaNode schema;
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;

  const _SchemaFields({
    super.key,
    required this.schema,
    required this.value,
    required this.onChanged,
  });

  void _set(String key, Object? next) {
    final copy = Map<String, dynamic>.from(value);
    if (next == null) {
      copy.remove(key);
    } else {
      copy[key] = next;
    }
    onChanged(copy);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in schema.properties.entries)
          _SchemaField(
            fieldKey: entry.key,
            label: entry.value.description.isNotEmpty
                ? entry.value.description
                : entry.key,
            schema: entry.value,
            value: value[entry.key],
            onChanged: (next) => _set(entry.key, next),
          ),
      ],
    );
  }
}

class _SchemaField extends StatelessWidget {
  final String fieldKey;
  final String label;
  final PluginSchemaNode schema;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  const _SchemaField({
    required this.fieldKey,
    required this.label,
    required this.schema,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (schema.type == 'object' && schema.properties.isNotEmpty) {
      final nested = value is Map
          ? Map<String, dynamic>.from(value! as Map)
          : <String, dynamic>{};
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ExpansionTile(
          title: Text(label, style: const TextStyle(fontSize: 13.5)),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(left: 10),
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            _SchemaFields(
              schema: schema,
              value: nested,
              onChanged: onChanged,
            ),
          ],
        ),
      );
    }

    if (schema.enumValues.isNotEmpty) {
      final current = value?.toString() ?? '';
      final options = <String>[
        if (!schema.enumValues.contains(current)) '',
        ...schema.enumValues,
      ];
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          initialValue: current,
          isExpanded: true,
          decoration: _decoration(label),
          items: [
            for (final option in options)
              DropdownMenuItem(
                value: option,
                child: Text(option.isEmpty ? '（未设置）' : option),
              ),
          ],
          onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
        ),
      );
    }

    if (schema.type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: const TextStyle(fontSize: 13.5)),
        subtitle: _helperText(),
        value: value == true,
        onChanged: (v) => onChanged(v),
      );
    }

    if (schema.type == 'array') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _ArrayField(
          fieldKey: fieldKey,
          label: label,
          schema: schema.items,
          value: value is List ? List<dynamic>.from(value! as List) : const [],
          onChanged: onChanged,
        ),
      );
    }

    if (schema.type == 'object') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _JsonField(
          label: label,
          value: value,
          decoration: _decoration(label),
          allowEmpty: !schema.required,
          onChanged: onChanged,
        ),
      );
    }

    final controllerText = value?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        key: ValueKey('$fieldKey-scalar'),
        initialValue: controllerText,
        keyboardType: schema.type == 'number' || schema.type == 'integer'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: _decoration(label),
        onChanged: (v) {
          final raw = v.trim();
          if (raw.isEmpty) {
            onChanged(null);
          } else if (schema.type == 'number' || schema.type == 'integer') {
            onChanged(num.tryParse(raw) ?? raw);
          } else {
            onChanged(v);
          }
        },
      ),
    );
  }

  InputDecoration _decoration(String label) {
    final hints = <String>[];
    if (schema.required) hints.add('必填');
    if (schema.defaultValue != null) {
      hints.add('默认: ${_shortJson(schema.defaultValue)}');
    }
    return InputDecoration(
      labelText: label,
      helperText: hints.isEmpty ? null : hints.join(' · '),
    );
  }

  Widget? _helperText() {
    final hints = <String>[];
    if (schema.required) hints.add('必填');
    if (schema.defaultValue != null) {
      hints.add('默认: ${_shortJson(schema.defaultValue)}');
    }
    if (hints.isEmpty) return null;
    return Text(
      hints.join(' · '),
      style: const TextStyle(fontSize: 11),
    );
  }
}

String _shortJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) return value;
  final text = value.toString();
  return text.length > 60 ? '${text.substring(0, 57)}…' : text;
}

class _ArrayField extends StatelessWidget {
  final String fieldKey;
  final String label;
  final PluginSchemaNode? schema;
  final List<dynamic> value;
  final ValueChanged<Object?> onChanged;

  const _ArrayField({
    required this.fieldKey,
    required this.label,
    required this.schema,
    required this.value,
    required this.onChanged,
  });

  Object _sample() {
    if (schema?.type == 'number' || schema?.type == 'integer') return 0;
    if (schema?.type == 'boolean') return false;
    if (schema?.type == 'object') return <String, dynamic>{};
    return '';
  }

  void _replace(int index, Object? next) {
    final copy = List<dynamic>.from(value);
    copy[index] = next;
    onChanged(copy);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: '添加一项',
              iconSize: 18,
              onPressed: () => onChanged([...value, _sample()]),
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        for (var i = 0; i < value.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: schema?.type == 'object' ||
                          schema?.type == 'array' ||
                          schema == null
                      ? _JsonField(
                          label: '$label ${i + 1}',
                          value: value[i],
                          allowEmpty: false,
                          onChanged: (next) => _replace(i, next),
                        )
                      : TextFormField(
                          key: ValueKey('$fieldKey-$i'),
                          initialValue: value[i]?.toString() ?? '',
                          keyboardType:
                              schema?.type == 'number' || schema?.type == 'integer'
                                  ? TextInputType.number
                                  : TextInputType.text,
                          decoration: InputDecoration(
                            labelText: '$label ${i + 1}',
                          ),
                          onChanged: (v) {
                            if (schema?.type == 'number' ||
                                schema?.type == 'integer') {
                              _replace(i, num.tryParse(v.trim()));
                            } else {
                              _replace(i, v);
                            }
                          },
                        ),
                ),
                IconButton(
                  tooltip: '移除',
                  iconSize: 18,
                  onPressed: () {
                    final copy = List<dynamic>.from(value)..removeAt(i);
                    onChanged(copy);
                  },
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _JsonField extends StatefulWidget {
  final String label;
  final Object? value;
  final InputDecoration? decoration;
  final bool allowEmpty;
  final ValueChanged<Object?> onChanged;

  const _JsonField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.decoration,
    this.allowEmpty = true,
  });

  @override
  State<_JsonField> createState() => _JsonFieldState();
}

class _JsonFieldState extends State<_JsonField> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _stringify(widget.value));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static String _stringify(Object? value) {
    if (value == null) return '';
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return '';
    }
  }

  void _onChanged(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      if (!widget.allowEmpty) {
        setState(() => _error = '不能为空');
        return;
      }
      setState(() => _error = null);
      widget.onChanged(null);
      return;
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map && decoded is! List) {
        setState(() => _error = '需要 JSON 对象或数组');
        return;
      }
      setState(() => _error = null);
      widget.onChanged(decoded);
    } on FormatException {
      setState(() => _error = 'JSON 格式不正确');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _ctrl,
          maxLines: 5,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: (widget.decoration ??
                  InputDecoration(labelText: widget.label))
              .copyWith(
            labelText: widget.label,
            errorText: _error,
          ),
          onChanged: _onChanged,
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;

  const _Tag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          color: Colors.white.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

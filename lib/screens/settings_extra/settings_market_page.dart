import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Plugin Market (`market`) & External Plugin Sources (`external-plugin`).
class SettingsMarketPage extends StatefulWidget {
  final ChatController chatController;

  const SettingsMarketPage({super.key, required this.chatController});

  @override
  State<SettingsMarketPage> createState() => _SettingsMarketPageState();
}

class _SettingsMarketPageState extends State<SettingsMarketPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _packages = const [];
  List<Map<String, dynamic>> _marketplaces = const [];
  List<Map<String, dynamic>> _extPlugins = const [];
  bool _canManage = false;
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
        widget.chatController.api
            .fetchMarketPackages()
            .catchError((_) => const <String, dynamic>{}),
        widget.chatController.api
            .fetchExternalMarketplaces()
            .catchError((_) => const <Map<String, dynamic>>[]),
        widget.chatController.api
            .fetchExternalPlugins()
            .catchError((_) => const <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        final mkt = results[0] as Map<String, dynamic>;
        setState(() {
          _canManage = mkt['canManage'] == true;
          _packages = mkt['packages'] is List
              ? (mkt['packages'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : const [];
          _marketplaces = results[1] as List<Map<String, dynamic>>;
          _extPlugins = results[2] as List<Map<String, dynamic>>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addMarketplace() async {
    final urlCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加外部插件源'),
        content: TextField(
          controller: urlCtrl,
          decoration: const InputDecoration(
            labelText: 'Git / Marketplace URL',
            hintText: 'https://github.com/...',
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
    if (ok == true && urlCtrl.text.trim().isNotEmpty) {
      try {
        await widget.chatController.api
            .addExternalMarketplace(urlCtrl.text.trim());
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('添加失败: $e')));
        }
      }
    }
    urlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('插件市场与外部源'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '官方市场 (${_packages.length})'),
            Tab(text: '外部插件 (${_extPlugins.length})'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '添加外部源',
            onPressed: _addMarketplace,
            icon: const Icon(Icons.add_link_rounded),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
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
                    _packages.isEmpty
                        ? const Center(child: Text('暂无市场插件或无法连接 Registry'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _packages.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final p = _packages[i];
                              final name = (p['name'] ?? '').toString();
                              final installed = p['installed'] == true;
                              return Card(
                                child: ListTile(
                                  title: Text(name),
                                  subtitle: Text(
                                    (p['description'] ?? p['version'] ?? '')
                                        .toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: _canManage
                                      ? FilledButton.tonal(
                                          onPressed: () async {
                                            try {
                                              await widget.chatController.api
                                                  .marketPackageAction(
                                                name,
                                                installed
                                                    ? 'update'
                                                    : 'download',
                                              );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                      content: Text('操作已提交')),
                                                );
                                              }
                                              await _load();
                                            } catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(SnackBar(
                                                        content:
                                                            Text('操作失败: $e')));
                                              }
                                            }
                                          },
                                          child:
                                              Text(installed ? '更新' : '安装'),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                    ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        if (_marketplaces.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text('外部源',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          for (final m in _marketplaces)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text((m['name'] ?? m['url']).toString()),
                                subtitle: Text(
                                  '${m['url']} · ${m['pluginCount'] ?? 0} 个插件',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: '同步',
                                      icon: const Icon(Icons.sync_rounded),
                                      onPressed: () async {
                                        await widget.chatController.api
                                            .syncExternalMarketplace(
                                                m['id'].toString());
                                        await _load();
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppTheme.dangerRed),
                                      onPressed: () async {
                                        await widget.chatController.api
                                            .deleteExternalMarketplace(
                                                m['id'].toString());
                                        await _load();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('外部插件',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (_extPlugins.isEmpty)
                          const Center(child: Text('暂无外部插件'))
                        else
                          for (final ep in _extPlugins)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(
                                    (ep['name'] ?? ep['slug'] ?? '').toString()),
                                subtitle: Text(
                                  (ep['description'] ?? '').toString(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Switch(
                                  value: ep['installed'] == true,
                                  onChanged: (v) async {
                                    await widget.chatController.api
                                        .setExternalPluginState(
                                      ep['id'].toString(),
                                      installed: v,
                                      enabled: v,
                                    );
                                    await _load();
                                  },
                                ),
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
    );
  }
}

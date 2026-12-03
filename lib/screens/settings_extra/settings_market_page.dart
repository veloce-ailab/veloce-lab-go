import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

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
                                  onTap: () async {
                                    final changed =
                                        await Navigator.of(context).push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            _MarketPackageDetailPage(
                                          chatController: widget.chatController,
                                          initialPackage: p,
                                          canManage: _canManage,
                                        ),
                                      ),
                                    );
                                    if (changed == true && mounted) {
                                      await _load();
                                    }
                                  },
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

class _MarketPackageDetailPage extends StatefulWidget {
  final ChatController chatController;
  final Map<String, dynamic> initialPackage;
  final bool canManage;

  const _MarketPackageDetailPage({
    required this.chatController,
    required this.initialPackage,
    required this.canManage,
  });

  @override
  State<_MarketPackageDetailPage> createState() =>
      _MarketPackageDetailPageState();
}

class _MarketPackageDetailPageState extends State<_MarketPackageDetailPage> {
  late Map<String, dynamic> _pkg;
  bool _loading = true;
  bool _acting = false;
  String? _error;

  String get _name => (_pkg['name'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _pkg = Map<String, dynamic>.from(widget.initialPackage);
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await widget.chatController.api.fetchMarketPackageDetail(_name);
      if (!mounted) return;
      final merged = Map<String, dynamic>.from(_pkg);
      if (res['package'] is Map) {
        merged.addAll(Map<String, dynamic>.from(res['package'] as Map));
      }
      merged.addAll(res);
      setState(() => _pkg = merged);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(String action) async {
    setState(() => _acting = true);
    try {
      await widget.chatController.api.marketPackageAction(_name, action);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已提交 $action 操作')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('操作失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = _pkg['installed'] == true;
    final version = (_pkg['version'] ?? _pkg['latestVersion'] ?? '').toString();
    final installedVersion = (_pkg['installedVersion'] ?? '').toString();
    final desc = (_pkg['description'] ?? '').toString();
    final author = _pkg['author'] is Map
        ? ((_pkg['author'] as Map)['name'] ?? '').toString()
        : (_pkg['author'] ?? '').toString();
    final license = (_pkg['license'] ?? '').toString();
    final homepage = (_pkg['homepage'] ?? '').toString();
    final readme = (_pkg['readme'] ?? '').toString();
    final keywords = _pkg['keywords'] is List
        ? (_pkg['keywords'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_name.replaceFirst('@velocelab/', '')),
        actions: [
          IconButton(
            tooltip: '刷新详情',
            onPressed: _loading ? null : _loadDetail,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                    ),
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(desc, style: const TextStyle(fontSize: 13.5, height: 1.45)),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (version.isNotEmpty)
                        Chip(
                          label: Text('最新 v$version',
                              style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (installed)
                        Chip(
                          avatar: const Icon(Icons.check_circle_rounded,
                              size: 15, color: AppTheme.successGreen),
                          label: Text(
                            installedVersion.isNotEmpty
                                ? '已安装 v$installedVersion'
                                : '已安装',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (author.isNotEmpty)
                        Chip(
                          label: Text('作者: $author',
                              style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (license.isNotEmpty)
                        Chip(
                          label: Text(license,
                              style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  if (homepage.startsWith('http')) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => launchUrl(
                        Uri.parse(homepage),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.open_in_new_rounded,
                              size: 15, color: AppTheme.primarySeed),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              homepage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.primarySeed,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (widget.canManage) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _acting
                                ? null
                                : () => _runAction(
                                    installed ? 'update' : 'download'),
                            icon: _acting
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : Icon(
                                    installed
                                        ? Icons.system_update_alt_rounded
                                        : Icons.download_rounded,
                                    size: 17,
                                  ),
                            label: Text(installed ? '更新插件' : '安装插件'),
                          ),
                        ),
                        if (installed) ...[
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: _acting
                                ? null
                                : () => _runAction('uninstall'),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 17, color: AppTheme.dangerRed),
                            label: const Text('卸载',
                                style: TextStyle(color: AppTheme.dangerRed)),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (keywords.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in keywords)
                  Chip(
                    label: Text('#$k', style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('加载详情失败: $_error',
                  style: const TextStyle(color: AppTheme.dangerRed)),
            ),
          if (readme.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('README',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const Divider(height: 16),
                    MarkdownBody(data: readme, selectable: true),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

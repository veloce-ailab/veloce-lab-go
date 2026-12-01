import 'package:flutter/material.dart';

import '../models/settings_models.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// 已注册工具列表：支持本地搜索过滤，并区分默认挂载与「按需」挂载。
class SettingsToolsTab extends StatefulWidget {
  final SettingsController settingsController;

  const SettingsToolsTab({super.key, required this.settingsController});

  @override
  State<SettingsToolsTab> createState() => _SettingsToolsTabState();
}

class _SettingsToolsTabState extends State<SettingsToolsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.settingsController.refreshTools();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<RegisteredToolItem> _filtered(List<RegisteredToolItem> tools) {
    final key = _keyword.trim().toLowerCase();
    if (key.isEmpty) return tools;
    return tools
        .where((t) =>
            t.name.toLowerCase().contains(key) ||
            t.description.toLowerCase().contains(key))
        .toList();
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _toolCard(RegisteredToolItem tool) {
    final accent =
        tool.deferred ? AppTheme.warningAmber : AppTheme.successGreen;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.build_rounded, size: 16, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      tool.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _chip(tool.deferred ? '按需' : '默认', accent),
              ],
            ),
            if (tool.description.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                tool.description,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.62),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final controller = widget.settingsController;
        final all = controller.tools;
        final visible = _filtered(all);
        final error = controller.toolsError;
        final initialLoading = controller.loadingTools && all.isEmpty;

        return RefreshIndicator(
          onRefresh: controller.refreshTools,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      '已注册工具 (${all.length})',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: controller.loadingTools
                        ? null
                        : () => controller.refreshTools(),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('刷新'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '工具由插件按会话状态动态挂载；「按需」表示仅在需要时挂载。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _keyword = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索工具名称或描述',
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  suffixIcon: _keyword.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除',
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _keyword = '');
                          },
                        ),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              if (error != null) SettingsErrorCard(message: error),
              if (initialLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (all.isEmpty)
                SettingsStateView(
                  icon: Icons.handyman_outlined,
                  title: '暂无已注册工具',
                  detail: '插件挂载工具后，这里会显示可用的工具清单。',
                  actionLabel: '重新加载',
                  onAction: () => controller.refreshTools(),
                )
              else if (visible.isEmpty)
                SettingsStateView(
                  icon: Icons.search_off_rounded,
                  title: '没有匹配的工具',
                  detail: '尝试更换关键词，或清空搜索条件。',
                  actionLabel: '清空搜索',
                  onAction: () {
                    _searchCtrl.clear();
                    setState(() => _keyword = '');
                  },
                )
              else
                for (final tool in visible) _toolCard(tool),
            ],
          ),
        );
      },
    );
  }
}

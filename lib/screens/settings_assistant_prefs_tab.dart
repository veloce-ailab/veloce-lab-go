import 'package:flutter/material.dart';

import '../services/chat_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Assistant behaviour preferences, mirroring the web console's
/// `设置 → 助手`: which model names new conversations and which agent reviews
/// connector requests.
class SettingsAssistantPreferencePage extends StatefulWidget {
  final ChatController chatController;
  final SettingsController settingsController;

  const SettingsAssistantPreferencePage({
    super.key,
    required this.chatController,
    required this.settingsController,
  });

  @override
  State<SettingsAssistantPreferencePage> createState() =>
      _SettingsAssistantPreferencePageState();
}

class _SettingsAssistantPreferencePageState
    extends State<SettingsAssistantPreferencePage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int _titleChannelId = 0;
  String _titleModel = '';
  String _titleScope = 'recent';
  String _approvalAgentId = '';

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
      final data = await widget.chatController.api.fetchUserChatSettings();
      if (!mounted) return;
      setState(() {
        _titleChannelId = (data['title_user_channel_id'] as num?)?.toInt() ?? 0;
        _titleModel = (data['title_model_name'] ?? '').toString();
        final scope = (data['title_generation_scope'] ?? 'recent').toString();
        _titleScope = scope == 'all' ? 'all' : 'recent';
        _approvalAgentId =
            (data['connector_approval_agent_id'] ?? '').toString();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.chatController.api.updateUserChatSettings({
        'title_model_name': _titleModel.trim(),
        'title_user_channel_id': _titleChannelId,
        'title_generation_scope': _titleScope,
        'connector_approval_agent_id': _approvalAgentId,
      });
      if (!mounted) return;
      showSettingsSnack(context, '助手偏好已保存');
    } catch (e) {
      if (!mounted) return;
      showSettingsSnack(context, '保存失败: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<String> get _models {
    final catalog = widget.chatController.catalog;
    if (_titleChannelId > 0) {
      for (final c in catalog) {
        if (c.id == _titleChannelId) return c.models;
      }
    }
    final all = <String>{};
    for (final c in catalog) {
      all.addAll(c.models);
    }
    return all.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('助手偏好'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_error != null) SettingsErrorCard(message: _error!),
                const SettingsSectionHeader(title: '会话标题生成'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '新会话创建后由指定模型生成标题；留空则使用默认模型。',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          initialValue: _titleChannelId,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: '标题模型渠道'),
                          items: [
                            const DropdownMenuItem(
                              value: 0,
                              child: Text('跟随会话默认渠道'),
                            ),
                            for (final c in widget.chatController.catalog)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(c.name),
                              ),
                          ],
                          onChanged: (v) => setState(() {
                            _titleChannelId = v ?? 0;
                            if (!_models.contains(_titleModel)) _titleModel = '';
                          }),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _models.contains(_titleModel)
                              ? _titleModel
                              : '',
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: '标题模型'),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('使用默认模型'),
                            ),
                            for (final m in _models)
                              DropdownMenuItem(value: m, child: Text(m)),
                          ],
                          onChanged: (v) =>
                              setState(() => _titleModel = v ?? ''),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _titleScope,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: '生成范围',
                            helperText: '「仅首条消息」只在会话第一次对话时生成标题',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'recent',
                              child: Text('仅首条消息'),
                            ),
                            DropdownMenuItem(
                              value: 'all',
                              child: Text('每轮对话都刷新'),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _titleScope = v ?? 'recent'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SettingsSectionHeader(title: '连接器审批'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '会话需要审批工具调用时，默认交给该助理处理；未指定则使用当前会话助理。',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _approvalAgentId,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: '审批助理'),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('跟随会话助理'),
                            ),
                            for (final a in widget.chatController.agents)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  a.name.isEmpty ? a.id : a.name,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _approvalAgentId = v ?? ''),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: const Text('保存偏好'),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '部分选项依赖 advanced-chat 插件与已配置渠道。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Exposed for the main settings list so the entry keeps a stable icon colour.
Color get assistantPreferenceColor => AppTheme.accentViolet;
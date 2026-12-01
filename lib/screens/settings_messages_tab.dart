import 'package:flutter/material.dart';

import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// Message inbox and per-type notification switches, mirroring the web
/// console's `设置 → 通知与消息`.
class SettingsMessagesTab extends StatefulWidget {
  final SettingsController settingsController;

  const SettingsMessagesTab({super.key, required this.settingsController});

  @override
  State<SettingsMessagesTab> createState() => _SettingsMessagesTabState();
}

class _SettingsMessagesTabState extends State<SettingsMessagesTab> {
  final Set<String> _busyKeys = {};

  @override
  void initState() {
    super.initState();
    // The refresh notifies listeners synchronously, so it waits for the first
    // frame rather than interrupting this route's build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.settingsController.refreshMessages();
    });
  }

  Future<void> _toggle(String plugin, String type, bool enabled) async {
    final key = '$plugin::$type';
    if (_busyKeys.contains(key)) return;
    setState(() => _busyKeys.add(key));
    try {
      await widget.settingsController.setMessagePreference(
        plugin: plugin,
        type: type,
        enabled: enabled,
      );
    } catch (e) {
      if (mounted) {
        showSettingsSnack(context, '保存通知偏好失败: $e');
      }
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'advanced-chat:completed':
        return Icons.task_alt_rounded;
      case 'advanced-chat:failed':
        return Icons.error_outline_rounded;
      case 'advanced-chat:approval':
        return Icons.verified_user_outlined;
      case 'advanced-chat:question':
        return Icons.help_outline_rounded;
      case 'update-checker:plugin-update':
        return Icons.system_update_alt_rounded;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  String _pluginLabel(String plugin) {
    switch (plugin) {
      case 'message':
        return '消息中心';
      case 'advanced-chat':
        return '高级对话';
      case 'update-checker':
        return '插件更新';
      default:
        return plugin;
    }
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空全部消息？'),
        content: const Text('所有已读与未读消息都会被删除，此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.settingsController.clearMessages();
      if (mounted) showSettingsSnack(context, '消息已清空');
    } catch (e) {
      if (mounted) showSettingsSnack(context, '清空失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final ctrl = widget.settingsController;
        final types = ctrl.messageCatalog.types;
        final plugins = ctrl.messageCatalog.pluginOrder;
        final messages = ctrl.messages;

        return Scaffold(
          appBar: AppBar(
            title: const Text('通知与消息'),
            actions: [
              IconButton(
                tooltip: '发送测试消息',
                onPressed: () async {
                  try {
                    await ctrl.sendTestMessage();
                    if (context.mounted) {
                      showSettingsSnack(context, '测试消息已发送');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      showSettingsSnack(context, '发送失败: $e');
                    }
                  }
                },
                icon: const Icon(Icons.send_rounded),
              ),
              IconButton(
                tooltip: '清空消息',
                onPressed: messages.isEmpty ? null : _confirmClear,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: ctrl.refreshMessages,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (ctrl.messagesError != null)
                  SettingsErrorCard(message: ctrl.messagesError!),
                if (ctrl.loadingMessages && messages.isEmpty && types.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                const SettingsSectionHeader(title: '通知类型'),
                if (types.isEmpty)
                  const SettingsStateView(
                    icon: Icons.notifications_off_outlined,
                    title: '当前实例没有注册通知类型',
                    detail: '通知类型由插件注册，例如任务完成、任务失败、审批请求与插件更新。',
                  )
                else
                  for (final plugin in plugins)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _pluginLabel(plugin),
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: ctrl.messageCatalog
                                      .isPluginEnabled(plugin),
                                  onChanged: _busyKeys.contains('$plugin::')
                                      ? null
                                      : (v) => _toggle(plugin, '', v),
                                ),
                              ],
                            ),
                            for (final type in types.where(
                                (t) => t.plugin == plugin))
                              Padding(
                                padding:
                                    const EdgeInsets.only(bottom: 2),
                                child: Row(
                                  children: [
                                    Icon(
                                      _iconFor(type.id),
                                      size: 16,
                                      color: Colors.white
                                          .withValues(alpha: 0.5),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        type.label.isEmpty
                                            ? type.id
                                            : type.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.white
                                              .withValues(alpha: 0.72),
                                        ),
                                      ),
                                    ),
                                    Switch(
                                      value: ctrl.messageCatalog
                                          .isTypeEnabled(plugin, type.id),
                                      onChanged: ctrl.messageCatalog
                                              .isPluginEnabled(plugin)
                                          ? (v) => _toggle(plugin, type.id, v)
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                const SettingsSectionHeader(title: '消息列表'),
                if (messages.isEmpty && !ctrl.loadingMessages)
                  const SettingsStateView(
                    icon: Icons.inbox_outlined,
                    title: '暂无消息',
                    detail: '任务完成、失败或需要审批时，实例会把提醒投递到这里。',
                  )
                else
                  for (final message in messages)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          _iconFor(message.type),
                          color: message.read
                              ? Colors.white38
                              : AppTheme.primarySeed,
                        ),
                        title: Text(
                          message.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: message.read
                                ? FontWeight.normal
                                : FontWeight.w600,
                          ),
                        ),
                        subtitle: message.subtitle.isEmpty
                            ? null
                            : Text(
                                message.subtitle,
                                style: const TextStyle(fontSize: 12),
                              ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!message.read)
                              IconButton(
                                tooltip: '标记已读',
                                iconSize: 18,
                                onPressed: () async {
                                  try {
                                    await ctrl.markMessageRead(message.id);
                                  } catch (e) {
                                    if (context.mounted) {
                                      showSettingsSnack(
                                          context, '标记失败: $e');
                                    }
                                  }
                                },
                                icon: const Icon(Icons.check_rounded),
                              ),
                            IconButton(
                              tooltip: '删除',
                              iconSize: 18,
                              onPressed: () async {
                                try {
                                  await ctrl.deleteMessage(message.id);
                                } catch (e) {
                                  if (context.mounted) {
                                    showSettingsSnack(context, '删除失败: $e');
                                  }
                                }
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: AppTheme.dangerRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                if (messages.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '共 ${messages.length} 条消息 · 未读 ${ctrl.unreadMessageCount} 条',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

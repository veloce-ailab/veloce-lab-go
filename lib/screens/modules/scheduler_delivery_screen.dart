import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Scheduled Tasks (`scheduler`) & Result Deliveries (`delivery`).
class SchedulerAndDeliveryScreen extends StatefulWidget {
  final ChatController chatController;
  final int initialTab;

  const SchedulerAndDeliveryScreen({
    super.key,
    required this.chatController,
    this.initialTab = 0,
  });

  @override
  State<SchedulerAndDeliveryScreen> createState() =>
      _SchedulerAndDeliveryScreenState();
}

class _SchedulerAndDeliveryScreenState extends State<SchedulerAndDeliveryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _tasks = const [];
  List<Map<String, dynamic>> _deliveries = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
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
            .fetchScheduledTasks()
            .catchError((_) => const <Map<String, dynamic>>[]),
        widget.chatController.api
            .fetchDeliveries()
            .catchError((_) => const <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        setState(() {
          _tasks = results[0];
          _deliveries = results[1];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editTask([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final msgCtrl =
        TextEditingController(text: (existing?['message'] ?? '').toString());
    final intervalCtrl = TextEditingController(
      text: (existing?['interval_seconds'] ?? 3600).toString(),
    );
    String scheduleType = (existing?['schedule_type'] ?? 'interval').toString();
    if (!['manual', 'once', 'interval'].contains(scheduleType)) {
      scheduleType = 'interval';
    }
    bool enabled = existing?['enabled'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建定时任务' : '编辑定时任务'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '任务名称'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: scheduleType,
                  decoration: const InputDecoration(labelText: '调度类型'),
                  items: const [
                    DropdownMenuItem(value: 'interval', child: Text('固定间隔')),
                    DropdownMenuItem(value: 'manual', child: Text('手动触发')),
                    DropdownMenuItem(value: 'once', child: Text('单次执行')),
                  ],
                  onChanged: (v) =>
                      setD(() => scheduleType = v ?? 'interval'),
                ),
                if (scheduleType == 'interval') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: intervalCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: '间隔秒数（至少 60 秒）'),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
                ),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '发送给助理的指令',
                    alignLabelWithHint: true,
                  ),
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
      ),
    );

    if (ok == true && msgCtrl.text.trim().isNotEmpty) {
      final body = <String, dynamic>{
        'name': nameCtrl.text.trim().isEmpty ? '定时任务' : nameCtrl.text.trim(),
        'schedule_type': scheduleType,
        if (scheduleType == 'interval')
          'interval_seconds':
              (int.tryParse(intervalCtrl.text.trim()) ?? 3600).clamp(60, 9999999),
        'message': msgCtrl.text.trim(),
        'enabled': enabled,
      };
      try {
        if (existing == null) {
          await widget.chatController.api.createScheduledTask(body);
        } else {
          await widget.chatController.api
              .updateScheduledTask(existing['id'].toString(), body);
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
    msgCtrl.dispose();
    intervalCtrl.dispose();
  }

  Future<void> _editDelivery([Map<String, dynamic>? existing]) async {
    final nameCtrl =
        TextEditingController(text: (existing?['name'] ?? '').toString());
    final urlCtrl = TextEditingController(
        text: (existing?['webhook_url'] ?? '').toString());
    final emailCtrl =
        TextEditingController(text: (existing?['email_to'] ?? '').toString());
    String method = (existing?['method'] ?? 'webhook').toString();
    if (method != 'webhook' && method != 'email') method = 'webhook';
    bool enabled = existing?['enabled'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? '新建结果投递' : '编辑结果投递'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '名称'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: '投递方式'),
                  items: const [
                    DropdownMenuItem(value: 'webhook', child: Text('Webhook')),
                    DropdownMenuItem(value: 'email', child: Text('Email')),
                  ],
                  onChanged: (v) => setD(() => method = v ?? 'webhook'),
                ),
                const SizedBox(height: 8),
                if (method == 'webhook')
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(labelText: 'Webhook URL'),
                  )
                else
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: '收件人邮箱'),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  value: enabled,
                  onChanged: (v) => setD(() => enabled = v),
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
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final body = <String, dynamic>{
        'name': nameCtrl.text.trim(),
        'method': method,
        'webhook_url': urlCtrl.text.trim(),
        'email_to': emailCtrl.text.trim(),
        'enabled': enabled,
      };
      try {
        if (existing == null) {
          await widget.chatController.api.createDelivery(body);
        } else {
          await widget.chatController.api
              .updateDelivery(existing['id'].toString(), body);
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
    urlCtrl.dispose();
    emailCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('定时任务 & 结果投递'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '定时任务 (${_tasks.length})'),
            Tab(text: '结果投递 (${_deliveries.length})'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '新建',
            onPressed: () {
              if (_tabCtrl.index == 0) {
                _editTask();
              } else {
                _editDelivery();
              }
            },
            icon: const Icon(Icons.add_rounded),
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
                    _tasks.isEmpty
                        ? const Center(child: Text('暂无定时任务'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _tasks.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final t = _tasks[i];
                              final id = t['id'].toString();
                              final enabled = t['enabled'] != false;
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    Icons.schedule_rounded,
                                    color: enabled
                                        ? AppTheme.primarySeed
                                        : Colors.grey,
                                  ),
                                  title: Text((t['name'] ?? 'Task').toString()),
                                  subtitle: Text(
                                    '${t['schedule_type']} · ${t['last_status'] ?? "未运行"}\n${t['message'] ?? ""}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: '立即运行',
                                        icon: const Icon(
                                            Icons.play_arrow_rounded,
                                            color: AppTheme.successGreen),
                                        onPressed: () async {
                                          try {
                                            await widget.chatController.api
                                                .runScheduledTaskNow(id);
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(const SnackBar(
                                                      content: Text('已触发运行')));
                                            }
                                            await _load();
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content:
                                                          Text('运行失败: $e')));
                                            }
                                          }
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: AppTheme.dangerRed),
                                        onPressed: () async {
                                          await widget.chatController.api
                                              .deleteScheduledTask(id);
                                          await _load();
                                        },
                                      ),
                                    ],
                                  ),
                                  onTap: () => _editTask(t),
                                ),
                              );
                            },
                          ),
                    _deliveries.isEmpty
                        ? const Center(child: Text('暂无结果投递渠道'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _deliveries.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final d = _deliveries[i];
                              final id = d['id'].toString();
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    d['method'] == 'email'
                                        ? Icons.email_outlined
                                        : Icons.webhook_rounded,
                                    color: AppTheme.accentViolet,
                                  ),
                                  title: Text(
                                      (d['name'] ?? 'Delivery').toString()),
                                  subtitle: Text(
                                    d['method'] == 'email'
                                        ? (d['email_to'] ?? '').toString()
                                        : (d['webhook_url'] ?? '').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.dangerRed),
                                    onPressed: () async {
                                      try {
                                        await widget.chatController.api
                                            .deleteDelivery(id);
                                        await _load();
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(SnackBar(
                                                  content: Text('删除失败: $e')));
                                        }
                                      }
                                    },
                                  ),
                                  onTap: () => _editDelivery(d),
                                ),
                              );
                            },
                          ),
                  ],
                ),
    );
  }
}

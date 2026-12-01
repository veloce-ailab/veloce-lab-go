import 'package:flutter/material.dart';

import '../../models/workspace_tools_models.dart';
import '../../services/chat_controller.dart';
import '../../services/veloce_api_workspace_ext.dart';
import '../../theme/app_theme.dart';

/// Native Upstream Channel Quota / Balance Monitor (`quota-monitor`).
class QuotaMonitorScreen extends StatefulWidget {
  final ChatController chatController;

  const QuotaMonitorScreen({super.key, required this.chatController});

  @override
  State<QuotaMonitorScreen> createState() => _QuotaMonitorScreenState();
}

class _QuotaMonitorScreenState extends State<QuotaMonitorScreen> {
  QuotaBalancesData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(refresh: false);
  }

  Future<void> _load({required bool refresh}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.chatController.api
          .fetchQuotaBalances(refresh: refresh);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final channels = _data?.channels ?? const <QuotaChannelBalance>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('上游渠道配额监控'),
        actions: [
          IconButton(
            tooltip: '强制刷新余额',
            onPressed: _loading ? null : () => _load(refresh: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error!,
                        style: const TextStyle(color: AppTheme.dangerRed)),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(refresh: true),
                  child: channels.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('暂无可监控的上游渠道')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: channels.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final ch = channels[i];
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  ch.available
                                      ? Icons.account_balance_wallet_outlined
                                      : Icons.info_outline_rounded,
                                  color: ch.available
                                      ? AppTheme.successGreen
                                      : Colors.grey,
                                ),
                                title: Text('${ch.name} (${ch.type})'),
                                subtitle: Text(
                                  ch.available && ch.balance != null
                                      ? '余额: ${ch.balance!.toStringAsFixed(4)} ${ch.currency}'
                                          '${ch.used != null ? " · 已用 ${ch.used!.toStringAsFixed(4)}" : ""}'
                                      : (ch.note.isNotEmpty
                                          ? ch.note
                                          : (ch.supported ? '暂不可用' : '该渠道不支持查询余额')),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                trailing: ch.enabled
                                    ? const Chip(
                                        label: Text('启用',
                                            style: TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      )
                                    : const Chip(
                                        label: Text('禁用',
                                            style: TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

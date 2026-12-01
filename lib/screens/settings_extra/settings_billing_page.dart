import 'package:flutter/material.dart';

import '../../services/chat_controller.dart';
import '../../services/veloce_api_modules_ext.dart';
import '../../theme/app_theme.dart';

/// Native Billing settings (`billing`): Model Prices & User Quotas (Admin).
class SettingsBillingPage extends StatefulWidget {
  final ChatController chatController;

  const SettingsBillingPage({super.key, required this.chatController});

  @override
  State<SettingsBillingPage> createState() => _SettingsBillingPageState();
}

class _SettingsBillingPageState extends State<SettingsBillingPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _prices = const [];
  List<Map<String, dynamic>> _quotas = const [];
  String _currency = 'USD';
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
        widget.chatController.api.fetchModelPrices(),
        widget.chatController.api.fetchUserQuotas(),
      ]);
      if (mounted) {
        final pData = results[0];
        final qData = results[1];
        setState(() {
          _currency = (pData['currency'] ?? qData['currency'] ?? 'USD').toString();
          _prices = (pData['prices'] is List)
              ? (pData['prices'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : const [];
          _quotas = (qData['quotas'] is List)
              ? (qData['quotas'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : const [];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editPrice(Map<String, dynamic> p) async {
    final inCtrl =
        TextEditingController(text: (p['input_price'] ?? 0).toString());
    final outCtrl =
        TextEditingController(text: (p['output_price'] ?? 0).toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('编辑定价: ${p['model_name'] ?? p['model_config_id']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: inCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '输入单价 ($_currency / 1M)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: outCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '输出单价 ($_currency / 1M)'),
            ),
          ],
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
    );
    if (ok == true) {
      try {
        await widget.chatController.api.saveModelPrice({
          'channel_id': p['channel_id'],
          'model_config_id': p['model_config_id'],
          'input_price': double.tryParse(inCtrl.text.trim()) ?? 0,
          'output_price': double.tryParse(outCtrl.text.trim()) ?? 0,
        });
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    inCtrl.dispose();
    outCtrl.dispose();
  }

  Future<void> _editQuota(Map<String, dynamic> q) async {
    final limitCtrl = TextEditingController(
      text: q['limit_amount'] == null ? '' : q['limit_amount'].toString(),
    );
    String period = (q['period'] ?? 'total').toString();
    if (period != 'total' && period != 'monthly') period = 'total';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('设置用户配额: ${q['username'] ?? q['user_id']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: limitCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '配额上限 ($_currency，留空不限)',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: period,
                decoration: const InputDecoration(labelText: '周期'),
                items: const [
                  DropdownMenuItem(value: 'total', child: Text('总额度 (total)')),
                  DropdownMenuItem(
                      value: 'monthly', child: Text('按月重置 (monthly)')),
                ],
                onChanged: (v) => setD(() => period = v ?? 'total'),
              ),
            ],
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
    if (ok == true) {
      final raw = limitCtrl.text.trim();
      try {
        await widget.chatController.api.saveUserQuota({
          'user_id': q['user_id'],
          'limit_amount': raw.isEmpty ? null : double.tryParse(raw),
          'period': period,
        });
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('保存失败: $e')));
        }
      }
    }
    limitCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('计费与配额'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: '模型定价 (${_prices.length})'),
            Tab(text: '用户配额 (${_quotas.length})'),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _load,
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
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _prices.isEmpty
                        ? const Center(child: Text('暂无模型定价项'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _prices.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final p = _prices[i];
                              return Card(
                                child: ListTile(
                                  title: Text(
                                      '${p['model_name'] ?? "Model #${p['model_config_id']}"}'),
                                  subtitle: Text(
                                    '输入: ${p['input_price'] ?? 0} · 输出: ${p['output_price'] ?? 0} $_currency',
                                  ),
                                  trailing: const Icon(Icons.edit_outlined,
                                      size: 18),
                                  onTap: () => _editPrice(p),
                                ),
                              );
                            },
                          ),
                    _quotas.isEmpty
                        ? const Center(child: Text('暂无用户配额数据'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _quotas.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final q = _quotas[i];
                              final unlimited = q['unlimited'] == true;
                              return Card(
                                child: ListTile(
                                  title: Text(
                                      (q['username'] ?? q['email'] ?? 'User')
                                          .toString()),
                                  subtitle: Text(
                                    '已消费: ${q['spent'] ?? 0} $_currency · '
                                    '${unlimited ? "无上限" : "上限 ${q['limit_amount']} (${q['period']})"}',
                                  ),
                                  trailing: const Icon(Icons.edit_outlined,
                                      size: 18),
                                  onTap: () => _editQuota(q),
                                ),
                              );
                            },
                          ),
                  ],
                ),
    );
  }
}

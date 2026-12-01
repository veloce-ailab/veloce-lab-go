import 'package:flutter/material.dart';

import '../models/settings_models.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_common.dart';

/// 用量统计：按日期区间查询当前实例的请求与 Token 消耗，并用轻量横条展示
/// 每日趋势（不依赖图表库）。
class SettingsUsageTab extends StatefulWidget {
  final SettingsController settingsController;

  const SettingsUsageTab({super.key, required this.settingsController});

  @override
  State<SettingsUsageTab> createState() => _SettingsUsageTabState();
}

class _SettingsUsageTabState extends State<SettingsUsageTab> {
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = _to.subtract(const Duration(days: 29));
    // 控制器在发起请求前会同步 notifyListeners，放到首帧之后再调用，避免
    // 在 build 阶段触发监听者重建。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.settingsController.refreshUsage(from: _fmt(_from), to: _fmt(_to));
    });
  }

  String _fmt(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _thousands(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return negative ? '-$buffer' : buffer.toString();
  }

  String _money(double value) {
    final abs = value.abs();
    final raw = abs == 0
        ? '0.00'
        : (abs < 0.01 ? abs.toStringAsFixed(4) : abs.toStringAsFixed(2));
    final parts = raw.split('.');
    final sign = value < 0 ? '-' : '';
    return '$sign¥${_thousands(int.tryParse(parts.first) ?? 0)}.${parts.last}';
  }

  Future<void> _refresh() {
    return widget.settingsController.refreshUsage(
      from: _fmt(_from),
      to: _fmt(_to),
    );
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_from.isAfter(_to)) _from = _to;
      }
    });
  }

  Widget _dateField(
      {required String label, required DateTime value, required bool isFrom}) {
    return Expanded(
      child: InkWell(
        onTap: () => _pickDate(isFrom: isFrom),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.pillSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _fmt(value),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(String label, String value) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryGrid(UsageStatisticsItem usage) {
    final s = usage.summary;
    final entries = <(String, String)>[
      ('请求数', _thousands(s.requestCount)),
      ('总 Token', _thousands(s.totalTokens)),
      ('输入 Token', _thousands(s.inputTokens)),
      ('输出 Token', _thousands(s.outputTokens)),
      if (usage.hasBilling) ('费用', _money(s.cost)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in entries)
              SizedBox(
                width: width,
                child: _summaryCard(entry.$1, entry.$2),
              ),
          ],
        );
      },
    );
  }

  Widget _barRow(UsageDayPoint point, int maxTokens) {
    final ratio = maxTokens <= 0 || point.totalTokens <= 0
        ? 0.0
        : (point.totalTokens / maxTokens).clamp(0.03, 1.0).toDouble();
    final label =
        point.date.length >= 10 ? point.date.substring(5, 10) : point.date;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                height: 18,
                color: AppTheme.pillSurface,
                child: LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      Container(
                        width: constraints.maxWidth * ratio,
                        height: 18,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppTheme.primarySeed.withValues(alpha: 0.9),
                              AppTheme.accentViolet.withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 66,
            child: Text(
              _thousands(point.totalTokens),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 11.5,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dailyCard(UsageStatisticsItem usage) {
    final series = usage.series;
    var maxTokens = 0;
    for (final p in series) {
      if (p.totalTokens > maxTokens) maxTokens = p.totalTokens;
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (series.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    '所选时间范围暂无数据。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              )
            else
              for (final point in series) _barRow(point, maxTokens),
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
        final usage = controller.usage;
        final error = controller.usageError;
        final initialLoading = controller.loadingUsage && usage == null;

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              const SettingsSectionHeader(title: '统计区间'),
              Row(
                children: [
                  _dateField(label: '开始日期', value: _from, isFrom: true),
                  const SizedBox(width: 8),
                  _dateField(label: '结束日期', value: _to, isFrom: false),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      widget.settingsController
                          .refreshUsage(from: _fmt(_from), to: _fmt(_to));
                    },
                    child: const Text('筛选'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (error != null) ...[
                const SizedBox(height: 10),
                SettingsErrorCard(message: error),
              ],
              if (initialLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (usage != null) ...[
                const SettingsSectionHeader(title: '概览'),
                _summaryGrid(usage),
                const SettingsSectionHeader(title: '每日用量'),
                _dailyCard(usage),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
                child: Text(
                  '统计数据来自当前实例的用量记录，切换实例后请重新查询。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

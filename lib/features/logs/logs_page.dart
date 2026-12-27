import 'package:flutter/material.dart';

import '../../core/theme/design_tokens.dart';
import '../../core/widgets/prism_glass.dart';
import '../../state/lingqian_controller.dart';

class LogsPage extends StatelessWidget {
  const LogsPage({super.key, required this.controller});

  final LingQianController controller;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final logs = controller.logs;
    final padding = MediaQuery.paddingOf(context);

    return RefreshIndicator(
      color: p.brand,
      onRefresh: controller.refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          AppSpace.pageMargin,
          padding.top + 16,
          AppSpace.pageMargin,
          padding.bottom + 24,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '执行日志',
                      style: AppType.pageTitle.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '最近 100 条本地签到与系统巡检记录',
                      style: AppType.caption.copyWith(color: p.textTertiary),
                    ),
                  ],
                ),
              ),
              if (logs.isNotEmpty)
                TextButton(
                  onPressed: () => _confirmClear(context),
                  child: Text(
                    '清空',
                    style: TextStyle(color: p.textSecondary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (logs.isEmpty)
            CleanPanelCard(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Center(
                child: Text(
                  '暂无执行记录',
                  style: AppType.secondary.copyWith(color: p.textTertiary),
                ),
              ),
            )
          else
            CleanPanelCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < logs.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: p.divider),
                    _LogRow(entry: logs[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final p = Palette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空执行日志？', style: AppType.cardTitle),
        content: Text(
          '仅清除本地操作日志，不影响已绑定账号与定时任务。',
          style: AppType.body.copyWith(color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('取消', style: TextStyle(color: p.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.clearLogs();
    }
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry});

  final String entry;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final parts = entry.split('  ');
    final hasTs = parts.length >= 2;
    final ts = hasTs ? parts.first : '';
    final body = hasTs ? parts.sublist(1).join('  ') : entry;

    final Color dotColor;
    if (body.contains('已领取') || body.contains('已签到') || body.contains('授权成功')) {
      dotColor = AppColors.success;
    } else if (body.contains('失败') || body.contains('失效') || body.contains('过期')) {
      dotColor = AppColors.danger;
    } else {
      dotColor = p.brand;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ts.isNotEmpty) ...[
                  Text(
                    ts,
                    style: AppType.caption.copyWith(color: p.textTertiary),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  body,
                  style: AppType.body.copyWith(
                    fontSize: 13.5,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

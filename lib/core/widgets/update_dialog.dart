import 'package:flutter/material.dart';

import '../../data/services/update_service.dart';
import '../../state/update_controller.dart';
import '../theme/design_tokens.dart';

Future<void> showUpdateDialog(
  BuildContext context, {
  required UpdateController updateController,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AnimatedBuilder(
      animation: updateController,
      builder: (context, _) {
        final p = Palette.of(context);
        final rel = updateController.latestRelease;
        if (rel == null) {
          return AlertDialog(
            title: const Text('检查更新', style: AppType.cardTitle),
            content: Text(
              updateController.statusNote ?? '当前已是最新版本',
              style: AppType.body.copyWith(color: p.textSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('知道了'),
              ),
            ],
          );
        }

        final isNewer = updateController.hasUpdate;
        final badgeColor = rel.isPreRelease ? AppColors.warning : p.brand;

        return AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(
                  isNewer ? '发现新版本 ${rel.tagName}' : '版本信息 ${rel.tagName}',
                  style: AppType.cardTitle,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  rel.isPreRelease ? '测试版' : '正式版',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '当前版本：v${UpdateService.currentVersionString}'
                    '${rel.formattedSize.isNotEmpty ? '  ·  包体 ${rel.formattedSize}' : ''}',
                    style: AppType.caption.copyWith(color: p.textTertiary),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    rel.notes.isEmpty ? '本次发布未填写更新说明。' : rel.notes,
                    style: AppType.secondary.copyWith(color: p.textPrimary),
                  ),
                  if (updateController.downloading) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: updateController.downloadProgress > 0
                            ? updateController.downloadProgress
                            : null,
                        minHeight: 6,
                        backgroundColor: p.surfaceAlt,
                        valueColor: AlwaysStoppedAnimation(p.brand),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '正在下载安装包 ${(updateController.downloadProgress * 100).round()}%…',
                      style: AppType.caption.copyWith(color: p.brand),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: updateController.downloading
                  ? null
                  : () => Navigator.of(ctx).pop(),
              child: Text('稍后', style: TextStyle(color: p.textSecondary)),
            ),
            TextButton(
              onPressed: updateController.openReleasePage,
              child: const Text('GitHub 页面'),
            ),
            if (rel.apkUrl != null)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.brand,
                  foregroundColor: p.onBrand,
                ),
                onPressed: updateController.downloading
                    ? null
                    : updateController.downloadAndInstall,
                child: Text(updateController.downloading ? '下载中…' : '下载安装'),
              ),
          ],
        );
      },
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../core/theme/design_tokens.dart';
import '../../core/widgets/prism_glass.dart';
import '../../core/widgets/update_dialog.dart';
import '../../data/services/update_service.dart';
import '../../state/appearance_controller.dart';
import '../../state/lingqian_controller.dart';
import '../../state/update_controller.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.appearance,
    required this.updateController,
  });

  final LingQianController controller;
  final AppearanceController appearance;
  final UpdateController updateController;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final padding = MediaQuery.paddingOf(context);

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpace.pageMargin,
        padding.top + 16,
        AppSpace.pageMargin,
        padding.bottom + 24,
      ),
      children: [
        Text(
          '设置',
          style: AppType.pageTitle.copyWith(color: p.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          '自动调度、prism_ui 液态玻璃、GitHub 更新渠道',
          style: AppType.caption.copyWith(color: p.textTertiary),
        ),
        const SizedBox(height: 18),

        const _SectionLabel('自动化调度'),
        CleanPanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '后台自动签到',
                      style: AppType.cardTitle.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Android JobScheduler 每 6 小时低功耗巡检；系统决定执行时机，不保证精确整点。',
                      style: AppType.caption.copyWith(color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              prism.Switch(
                value: controller.autoEnabled,
                onChanged: controller.toggleAuto,
                semanticLabel: '后台自动签到',
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        const _SectionLabel('应用更新（GitHub Releases）'),
        CleanPanelCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '更新渠道',
                style: AppType.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '正式版仅检测稳定 Release；测试版同时探测 Pre-release（alpha / beta / rc）。',
                style: AppType.caption.copyWith(color: p.textSecondary),
              ),
              const SizedBox(height: 10),
              prism.SegmentedControl<UpdateChannel>(
                segments: const [
                  (UpdateChannel.stable, '正式版'),
                  (UpdateChannel.beta, '测试版'),
                ],
                value: updateController.channel,
                onChanged: updateController.setChannel,
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: p.divider),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '启动时自动检测更新',
                      style: AppType.body.copyWith(color: p.textPrimary),
                    ),
                  ),
                  prism.Switch(
                    value: updateController.autoCheck,
                    onChanged: updateController.setAutoCheck,
                    semanticLabel: '启动时自动检测更新',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: p.divider),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          updateController.statusNote ??
                              '当前版本 v${UpdateService.currentVersionString}',
                          style: AppType.secondary.copyWith(
                            color: updateController.hasUpdate
                                ? p.brand
                                : p.textSecondary,
                            fontWeight: updateController.hasUpdate
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '仓库：${UpdateService.repoOwner}/${UpdateService.repoName}',
                          style: AppType.caption.copyWith(color: p.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.brandSoft,
                      foregroundColor: p.brand,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: updateController.checking
                        ? null
                        : () async {
                            await updateController.checkForUpdates();
                            if (!context.mounted) return;
                            if (updateController.hasUpdate ||
                                updateController.latestRelease != null) {
                              await showUpdateDialog(
                                context,
                                updateController: updateController,
                              );
                            }
                          },
                    child: updateController.checking
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.brand,
                            ),
                          )
                        : Text(updateController.hasUpdate ? '查看更新' : '检查更新'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        const _SectionLabel('外观与液态玻璃'),
        CleanPanelCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '主题模式',
                style: AppType.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              prism.SegmentedControl<ThemeMode>(
                segments: const [
                  (ThemeMode.system, '跟随系统'),
                  (ThemeMode.light, '浅色'),
                  (ThemeMode.dark, '深色'),
                ],
                value: appearance.themeMode,
                onChanged: appearance.setThemeMode,
              ),
              const SizedBox(height: 18),
              Text(
                'prism_ui 液态玻璃档位',
                style: AppType.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '基于 FlClash 同款 prism_ui Fragment Shader（liquid_glass.frag）实时采样折射。',
                style: AppType.caption.copyWith(color: p.textSecondary),
              ),
              const SizedBox(height: 10),
              prism.SegmentedControl<GlassTier>(
                segments: const [
                  (GlassTier.off, '关闭'),
                  (GlassTier.standard, '标准'),
                  (GlassTier.ultra, '极致'),
                ],
                value: appearance.glassTier,
                onChanged: appearance.setGlassTier,
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        const _SectionLabel('本地安全与版本'),
        CleanPanelCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              const _InfoRow(label: '凭据加密', value: 'Android Keystore AES-GCM 256'),
              Divider(height: 1, indent: 16, endIndent: 16, color: p.divider),
              const _InfoRow(
                label: '支持平台',
                value: '8 大平台（含自定义 HTTPS 中转站）',
              ),
              Divider(height: 1, indent: 16, endIndent: 16, color: p.divider),
              const _InfoRow(
                label: '网络策略',
                value: '内置域名白名单 + 仅允许 HTTPS',
              ),
              Divider(height: 1, indent: 16, endIndent: 16, color: p.divider),
              const _InfoRow(label: '液态玻璃引擎', value: 'prism_ui 0.1.3 (Shader)'),
              Divider(height: 1, indent: 16, endIndent: 16, color: p.divider),
              const _InfoRow(
                label: '应用版本',
                value: 'v${UpdateService.currentVersionString} (Flutter)',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: AppType.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: p.textSecondary,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Text(label, style: AppType.body.copyWith(color: p.textPrimary)),
          const Spacer(),
          Text(value, style: AppType.caption.copyWith(color: p.textSecondary)),
        ],
      ),
    );
  }
}

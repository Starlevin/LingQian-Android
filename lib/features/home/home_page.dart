import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/design_tokens.dart';
import '../../core/widgets/prism_glass.dart';
import '../../core/widgets/update_dialog.dart';
import '../../data/models/provider_catalog.dart';
import '../../data/models/sign_account.dart';
import '../../state/lingqian_controller.dart';
import '../../state/update_controller.dart';
import 'add_account_sheet.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.glassTier,
    required this.updateController,
    required this.onOpenSettings,
  });

  final LingQianController controller;
  final GlassTier glassTier;
  final UpdateController updateController;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final accounts = controller.accounts;
    final done = controller.checkedInCount;
    final total = accounts.length;
    final progress = total == 0 ? 0.0 : done / total;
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
          // 顶部极简商业化标题栏
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '领签',
                      style: AppType.pageTitle.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '本机加密存储 · 无云服务器 · 支持 ${ProviderCatalog.all.length} 大平台',
                      style: AppType.caption.copyWith(color: p.textTertiary),
                    ),
                  ],
                ),
              ),
              _HeaderGlassIcon(
                icon: Icons.refresh_rounded,
                tooltip: '刷新状态',
                tier: glassTier,
                onTap: controller.refreshAll,
              ),
              const SizedBox(width: 8),
              _HeaderGlassIcon(
                icon: Icons.tune_rounded,
                tooltip: '外观与设置',
                tier: glassTier,
                onTap: onOpenSettings,
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (updateController.showHomeBanner &&
              updateController.latestRelease != null) ...[
            _UpdateAvailableCard(
              updateController: updateController,
              onOpen: () => showUpdateDialog(
                context,
                updateController: updateController,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 核心 KPI 概览面板
          CleanPanelCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '今日签到',
                      style: AppType.secondary.copyWith(color: p.textSecondary),
                    ),
                    const Spacer(),
                    Text(
                      controller.todayKey,
                      style: AppType.caption.copyWith(color: p.textTertiary),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$done',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                        height: 1.0,
                        color: p.textPrimary,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 4),
                      child: Text(
                        '/ $total 账号',
                        style: AppType.secondary.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    _StatusChip(
                      label: controller.autoEnabled ? '自动巡检已开启' : '仅手动签到',
                      color: controller.autoEnabled
                          ? AppColors.success
                          : p.textTertiary,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: p.surfaceAlt,
                    valueColor: AlwaysStoppedAnimation(p.brand),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.brand,
                      foregroundColor: p.onBrand,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppSpace.radiusButton,
                        ),
                      ),
                    ),
                    onPressed: controller.isAnyBusy
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            controller.runCheckinAll();
                          },
                    icon: controller.busyAll
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.onBrand,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(
                      controller.busyAll ? '正在执行全量签到…' : '立即签到全部账号',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 多平台快捷入口（2×2 极简网格）
          Row(
            children: [
              Expanded(
                child: _PlatformAddTile(
                  title: 'WorkBuddy',
                  subtitle: '国内版一键授权',
                  accent: ProviderCatalog.colorOf('workbuddy'),
                  disabled: controller.activeAuthSession != null,
                  onTap: () => controller.startLogin('workbuddy'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PlatformAddTile(
                  title: 'WB 国际版',
                  subtitle: 'workbuddy.ai',
                  accent: ProviderCatalog.colorOf('workbuddy-intl'),
                  disabled: controller.activeAuthSession != null,
                  onTap: () => controller.startLogin('workbuddy-intl'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PlatformAddTile(
                  title: 'Trae CN',
                  subtitle: '每日积分签到',
                  accent: ProviderCatalog.colorOf('trae-cn'),
                  disabled: false,
                  onTap: () {
                    final spec = ProviderCatalog.find('trae-cn')!;
                    showCredentialDialog(
                      context,
                      controller: controller,
                      spec: spec,
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PlatformAddTile(
                  title: '更多平台',
                  subtitle: '灵犀/小浣熊/中转站…',
                  icon: Icons.apps_rounded,
                  accent: p.brand,
                  disabled: false,
                  onTap: () => showAddPlatformSheet(
                    context,
                    controller: controller,
                  ),
                ),
              ),
            ],
          ),

          // 活跃授权轮询提示卡片
          if (controller.activeAuthSession != null) ...[
            const SizedBox(height: 12),
            _AuthPollingBanner(controller: controller),
          ],

          const SizedBox(height: 22),

          // 账号列表区
          Row(
            children: [
              Text(
                '已绑定账号',
                style: AppType.sectionTitle.copyWith(color: p.textPrimary),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => showAddPlatformSheet(
                  context,
                  controller: controller,
                ),
                icon: Icon(Icons.add_rounded, size: 17, color: p.brand),
                label: Text(
                  '添加账号',
                  style: AppType.caption.copyWith(
                    color: p.brand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          if (controller.loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (accounts.isEmpty)
            CleanPanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
              child: Column(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 28,
                    color: p.textTertiary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '尚未绑定账号',
                    style: AppType.cardTitle.copyWith(color: p.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '点击上方快捷入口或「更多平台」，支持 WorkBuddy 国内/国际、Trae CN、WPS 灵犀、小浣熊、LobsterAI、NewAPI 中转站与 Qoder CN。',
                    textAlign: TextAlign.center,
                    style: AppType.secondary.copyWith(color: p.textSecondary),
                  ),
                ],
              ),
            )
          else
            CleanPanelCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < accounts.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: p.divider,
                      ),
                    _AccountRow(
                      account: accounts[i],
                      todayKey: controller.todayKey,
                      loading: controller.isCheckingAccount(accounts[i].id),
                      disabled: controller.busyAll,
                      onCheckin: () => controller.runCheckinOne(accounts[i]),
                      onEdit: () => _openEditCredential(context, accounts[i]),
                      onRemove: () => _confirmRemove(context, accounts[i]),
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '提示：所有账号凭据仅保存在本机 Android Keystore 中，后台定时巡检与前台使用同一套加密库。',
              style: AppType.caption.copyWith(color: p.textTertiary),
            ),
          ),
        ],
      ),
    );
  }

  void _openEditCredential(BuildContext context, SignAccount account) {
    final spec = ProviderCatalog.find(account.provider);
    if (spec == null) return;
    if (spec.authMode == ProviderAuthMode.oauth && !spec.allowManualFallback) {
      controller.startLogin(spec.id);
      return;
    }
    showCredentialDialog(
      context,
      controller: controller,
      spec: spec,
      existing: account,
    );
  }

  Future<void> _confirmRemove(BuildContext context, SignAccount account) async {
    final p = Palette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('移除账号？', style: AppType.cardTitle),
        content: Text(
          '仅删除本机 Keystore 中的「${account.name}」凭据，不会注销官方账号。',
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
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.removeAccount(account);
    }
  }
}

class _HeaderGlassIcon extends StatelessWidget {
  const _HeaderGlassIcon({
    required this.icon,
    required this.tooltip,
    required this.tier,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final GlassTier tier;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: PrismGlassSurface(
          tier: tier,
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 20, color: p.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformAddTile extends StatelessWidget {
  const _PlatformAddTile({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.disabled,
    required this.onTap,
    this.icon = Icons.add_rounded,
  });

  final String title;
  final String subtitle;
  final Color accent;
  final bool disabled;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Opacity(
      opacity: disabled ? 0.5 : 1.0,
      child: InkWell(
        onTap: disabled
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap();
              },
        borderRadius: BorderRadius.circular(AppSpace.radiusCard),
        child: CleanPanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(color: p.textTertiary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthPollingBanner extends StatelessWidget {
  const _AuthPollingBanner({required this.controller});

  final LingQianController controller;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = controller.activeAuthSession!;
    final platform = ProviderCatalog.titleOf(session.provider);

    return CleanPanelCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: p.brand,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '等待 $platform 浏览器授权…',
                  style: AppType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              Text(
                '${controller.authElapsedSeconds}s',
                style: AppType.caption.copyWith(color: p.brand),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    side: BorderSide(color: p.divider),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: controller.openAuthUrl,
                  child: const Text('重新打开浏览器'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.35),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: controller.cancelLogin,
                child: const Text('取消'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.todayKey,
    required this.loading,
    required this.disabled,
    required this.onCheckin,
    required this.onEdit,
    required this.onRemove,
  });

  final SignAccount account;
  final String todayKey;
  final bool loading;
  final bool disabled;
  final VoidCallback onCheckin;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tone = account.statusTone(todayKey);
    final statusColor = switch (tone) {
      AccountStatusTone.success => AppColors.success,
      AccountStatusTone.error => AppColors.danger,
      AccountStatusTone.pending => AppColors.warning,
    };
    final badgeColor = ProviderCatalog.colorOf(account.provider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              tone == AccountStatusTone.success
                  ? Icons.check_circle_outline_rounded
                  : tone == AccountStatusTone.error
                      ? Icons.error_outline_rounded
                      : Icons.schedule_rounded,
              size: 20,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.cardTitle.copyWith(color: p.textPrimary),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        account.providerShort,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  account.lastState,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    color: tone == AccountStatusTone.error
                        ? AppColors.danger
                        : p.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            height: 34,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: p.brandSoft,
                foregroundColor: p.brand,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: disabled || loading ? null : onCheckin,
              child: loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.brand,
                      ),
                    )
                  : const Text(
                      '签到',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          PopupMenuButton<String>(
            enabled: !disabled && !loading,
            tooltip: '更多操作',
            icon: Icon(
              Icons.more_vert_rounded,
              size: 19,
              color: p.textTertiary,
            ),
            onSelected: (value) {
              if (value == 'edit') onEdit();
              if (value == 'remove') onRemove();
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'edit',
                child: Text('更新凭据 / 重新授权'),
              ),
              const PopupMenuItem(
                value: 'remove',
                child: Text(
                  '移除账号',
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpdateAvailableCard extends StatelessWidget {
  const _UpdateAvailableCard({
    required this.updateController,
    required this.onOpen,
  });

  final UpdateController updateController;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rel = updateController.latestRelease!;
    final accent = rel.isPreRelease ? AppColors.warning : p.brand;

    return CleanPanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.system_update_rounded, size: 19, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '发现${rel.isPreRelease ? '测试版' : '正式版'} ${rel.tagName}',
                  style: AppType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                Text(
                  '点击查看更新日志并下载安装',
                  style: AppType.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpen,
            child: Text(
              '更新',
              style: TextStyle(color: accent, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 17, color: p.textTertiary),
            onPressed: updateController.dismissHomeBanner,
          ),
        ],
      ),
    );
  }
}

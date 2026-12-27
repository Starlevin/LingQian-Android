import 'package:flutter/material.dart';

enum ProviderAuthMode {
  /// 支持官方浏览器 OAuth / PKCE 一键授权，同时也可兜底手动导入凭据。
  oauth,

  /// 通过安全弹窗手动粘贴 Token / Cookie 等凭据，直接加密写入本机 Keystore。
  manual,
}

class ProviderSpec {
  const ProviderSpec({
    required this.id,
    required this.title,
    required this.shortName,
    required this.subtitle,
    required this.badgeColor,
    required this.unit,
    required this.authMode,
    this.allowManualFallback = false,
    this.recommended = false,
    this.tokenLabel = 'Access Token',
    this.tokenHint = '',
    this.guideText = '',
    this.needsHost = false,
    this.defaultHost = '',
    this.extraFieldLabel,
    this.extraFieldHint,
    this.supportsRefreshToken = false,
    this.refreshTokenLabel = 'Refresh Token（可选）',
    this.refreshTokenHint = '',
  });

  final String id;
  final String title;
  final String shortName;
  final String subtitle;
  final Color badgeColor;
  final String unit;
  final ProviderAuthMode authMode;
  final bool allowManualFallback;
  final bool recommended;
  final String tokenLabel;
  final String tokenHint;
  final String guideText;
  final bool needsHost;
  final String defaultHost;
  final String? extraFieldLabel;
  final String? extraFieldHint;
  final bool supportsRefreshToken;
  final String refreshTokenLabel;
  final String refreshTokenHint;
}

/// 领签支持的全部 AI 签到平台目录（全部基于公开/实测可用的 HTTP 接口）。
abstract final class ProviderCatalog {
  static const List<ProviderSpec> all = [
    ProviderSpec(
      id: 'workbuddy',
      title: 'WorkBuddy · 国内版',
      shortName: 'WorkBuddy',
      subtitle: '一键网页授权 · 每日领 Credits',
      badgeColor: Color(0xFF0E7490),
      unit: 'Credits',
      authMode: ProviderAuthMode.oauth,
      allowManualFallback: true,
      recommended: true,
      tokenLabel: 'Access Token (JWT)',
      tokenHint: 'eyJ...',
      supportsRefreshToken: true,
      refreshTokenHint: '填入后支持自动续期',
      guideText: '推荐直接点击「浏览器授权」。若手动录入，可粘贴 WorkBuddy 国内版的 accessToken 与可选 refreshToken。',
    ),
    ProviderSpec(
      id: 'workbuddy-intl',
      title: 'WorkBuddy · 国际版',
      shortName: 'WB 国际',
      subtitle: 'workbuddy.ai 一键授权 · 自动续期',
      badgeColor: Color(0xFF0284C7),
      unit: 'Credits',
      authMode: ProviderAuthMode.oauth,
      allowManualFallback: true,
      recommended: true,
      tokenLabel: 'Access Token (JWT)',
      tokenHint: 'eyJ...',
      supportsRefreshToken: true,
      refreshTokenHint: '填入后支持自动续期',
      guideText: '国际版走 www.workbuddy.ai 官方授权流程，支持 refreshToken 自动续期；国内网络无法直连时请先确保网络可达。',
    ),
    ProviderSpec(
      id: 'trae-cn',
      title: 'Trae · 国内版',
      shortName: 'Trae CN',
      subtitle: 'api.trae.cn 每日积分签到',
      badgeColor: Color(0xFF7C3AED),
      unit: '积分',
      authMode: ProviderAuthMode.manual,
      recommended: true,
      tokenLabel: 'Access Token (JWT)',
      tokenHint: '支持直接粘贴或带 Cloud-IDE-JWT 前缀',
      extraFieldLabel: 'Device ID（可选）',
      extraFieldHint: '桌面端 telemetry.devDeviceId',
      guideText: '可在电脑 Trae CLI 的 ~/.trae-cn/cli/auth.json 或旧版 trae-jwt-token 中复制 access_token（仅国内版账号支持）。',
    ),
    ProviderSpec(
      id: 'wps-lingxi',
      title: 'WPS 灵犀',
      shortName: 'WPS 灵犀',
      subtitle: '每日签到领智点 · 记录连签天数',
      badgeColor: Color(0xFF2563EB),
      unit: '智点',
      authMode: ProviderAuthMode.manual,
      recommended: true,
      tokenLabel: 'wps_sid Cookie',
      tokenHint: '仅粘贴 wps_sid 的值或完整 Cookie',
      guideText: '在浏览器登录 lingxi.wps.cn，开发者工具 → Application → Cookies 中复制 wps_sid 即可。',
    ),
    ProviderSpec(
      id: 'xiaohuanxiong',
      title: '商汤小浣熊',
      shortName: '小浣熊',
      subtitle: '激活会话 + 领取每日积分',
      badgeColor: Color(0xFFEA580C),
      unit: '积分',
      authMode: ProviderAuthMode.manual,
      recommended: true,
      tokenLabel: 'xhx_token 或整条 Cookie',
      tokenHint: '支持粘贴裸 token 或含 xhx_token=... 的 Cookie',
      extraFieldLabel: '团队编码 Org Code（可选）',
      extraFieldHint: '仅企业/团队版账号需要',
      guideText: '登录 xiaohuanxiong.com 后，在浏览器 Cookie 中复制 xhx_token（旧版 *raccoon_token 亦可）。',
    ),
    ProviderSpec(
      id: 'lobsterai',
      title: '有道 LobsterAI',
      shortName: 'LobsterAI',
      subtitle: '自动探测活动位 · 支持 Token 续期',
      badgeColor: Color(0xFFD97706),
      unit: '积分',
      authMode: ProviderAuthMode.manual,
      recommended: true,
      tokenLabel: 'Access Token (JWT)',
      tokenHint: 'eyJ...',
      supportsRefreshToken: true,
      refreshTokenLabel: 'Refresh Token（建议填写）',
      refreshTokenHint: '有效期约 180 天，可自动续期',
      guideText: '在有道 LobsterAI 登录态中提取 accessToken 与 refreshToken（若仅填 accessToken，约 30 天后需重新录入）。',
    ),
    ProviderSpec(
      id: 'newapi',
      title: 'NewAPI / AnyRouter',
      shortName: '中转站',
      subtitle: '通用 /api/user/checkin 每日签到',
      badgeColor: Color(0xFF059669),
      unit: '额度',
      authMode: ProviderAuthMode.manual,
      recommended: true,
      needsHost: true,
      defaultHost: 'https://anyrouter.top',
      tokenLabel: 'Cookie 或 Access Token',
      tokenHint: 'session=... 或系统访问令牌',
      extraFieldLabel: 'New-Api-User ID（可选）',
      extraFieldHint: '数字用户 ID，如 12345',
      guideText: '适配 AnyRouter、AgentRouter 及大部分基于 New-API / One-API 的公益与中转站点（需 HTTPS，无强制 Cloudflare 拦截）。',
    ),
    ProviderSpec(
      id: 'qoder-cn',
      title: 'Qoder · 国内版',
      shortName: 'Qoder CN',
      subtitle: '活动福利领取（当前常无免费签到）',
      badgeColor: Color(0xFF64748B),
      unit: 'Credits',
      authMode: ProviderAuthMode.oauth,
      recommended: false,
      guideText: '使用阿里云 SSO + PKCE 授权；国际版需额外设备校验，暂不支持。',
    ),
  ];

  static final Map<String, ProviderSpec> _byId = {
    for (final spec in all) spec.id: spec,
  };

  static ProviderSpec? find(String id) => _byId[id];

  static String titleOf(String id) => _byId[id]?.title ?? id;

  static String shortOf(String id) => _byId[id]?.shortName ?? id;

  static Color colorOf(String id) =>
      _byId[id]?.badgeColor ?? const Color(0xFF64748B);
}

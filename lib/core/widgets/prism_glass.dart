import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/design_tokens.dart';

enum GlassTier { off, standard, ultra }

/// prism_ui 主题映射（与商业化浅/深色板同源）。
prism.ThemeData buildPrismTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = prism.ColorScheme(
    brightness: brightness,
    primary: p.brand,
    onPrimary: p.onBrand,
    primaryContainer: p.brandSoft,
    onPrimaryContainer: p.textPrimary,
    secondary: p.brand,
    onSecondary: p.onBrand,
    secondaryContainer: p.surfaceAlt,
    onSecondaryContainer: p.textPrimary,
    error: AppColors.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
    onSurfaceVariant: p.textSecondary,
    surfaceContainerLowest: p.background,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surfaceAlt,
    surfaceContainerHigh: p.surfaceAlt,
    surfaceContainerHighest: p.surfaceAlt,
    outline: p.divider,
    outlineVariant: p.divider,
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: p.textPrimary,
    onInverseSurface: p.background,
    inversePrimary: p.brand,
    surfaceTint: Colors.transparent,
  );
  return prism.ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
  );
}

/// FlClash 同款 prism_ui 真 Shader（liquid_glass.frag）参数调校：
/// 浅色保持清透收边，深色增强折射与边缘高光。
prism.LiquidGlassStyle buildPrismGlassStyle(
  BuildContext context, {
  required GlassTier tier,
  bool thick = false,
}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final p = Palette.of(context);
  final isUltra = tier == GlassTier.ultra;

  final opacity = (dark ? (isUltra ? 0.44 : 0.50) : (isUltra ? 0.56 : 0.66)) +
      (thick ? 0.06 : 0.0);
  final blur = isUltra ? 10.0 : 7.0;
  final refraction = (isUltra ? 68.0 : 46.0) + (thick ? 12.0 : 0.0);
  final bevel = (isUltra ? 20.0 : 14.0) + (thick ? 4.0 : 0.0);
  final dispersion = isUltra ? 0.42 : 0.22;

  if (dark) {
    return prism.LiquidGlassStyle(
      tint: p.surface.withValues(alpha: opacity.clamp(0.0, 0.94)),
      contrast: -0.35,
      blur: blur,
      refraction: refraction,
      bevel: bevel,
      saturation: 2.0,
      rim: 0.72,
      rimWidth: 1.2,
      rimTail: 0.17,
      rimFocus: 1.0,
      rimAdded: 0.34,
      dispersion: dispersion,
      hairlineSide: 0.72,
    );
  }

  return prism.LiquidGlassStyle(
    tint: Colors.white.withValues(alpha: opacity.clamp(0.0, 0.94)),
    contrast: 0.35,
    blur: blur,
    refraction: refraction,
    bevel: bevel,
    saturation: 1.65,
    rim: 0.62,
    rimWidth: 1.1,
    dispersion: dispersion,
    hairlineSide: 0.38,
  );
}

/// 真实 prism_ui 液态玻璃容器；当档位为 off 时降级为极简商业白/深灰卡片。
class PrismGlassSurface extends StatelessWidget {
  const PrismGlassSurface({
    super.key,
    required this.child,
    required this.tier,
    this.borderRadius,
    this.thick = false,
    this.pressed = false,
  });

  final Widget child;
  final GlassTier tier;
  final BorderRadius? borderRadius;
  final bool thick;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? BorderRadius.circular(AppSpace.radiusCard);

    if (tier == GlassTier.off) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: radius,
          border: Border.all(
            color: dark ? p.divider : p.divider.withValues(alpha: 0.75),
            width: 0.9,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.16 : 0.03),
              blurRadius: dark ? 10 : 18,
              offset: Offset(0, dark ? 3 : 2),
            ),
          ],
        ),
        child: child,
      );
    }

    return prism.LiquidGlass(
      style: buildPrismGlassStyle(context, tier: tier, thick: thick),
      borderRadius: radius,
      pressed: pressed,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.24 : 0.045),
          blurRadius: dark ? 16 : 22,
          offset: Offset(0, dark ? 4 : 3),
        ),
      ],
      child: child,
    );
  }
}

/// 商业化简洁实底卡片（用于主面板信息层级，避免满屏玻璃导致视觉疲劳）。
class CleanPanelCard extends StatelessWidget {
  const CleanPanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = AppSpace.radiusCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: dark ? p.divider : p.divider.withValues(alpha: 0.8),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.14 : 0.025),
            blurRadius: dark ? 10 : 16,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

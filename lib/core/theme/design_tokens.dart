import 'package:flutter/material.dart';

/// 领签商业化简洁设计令牌：浅色默认（极浅灰白 + 纯白卡片 + 深海青主色），
/// 深色中性沉稳（中性黑灰 + 柔和冰青主色），禁止廉价霓虹与杂乱装饰。
abstract final class AppColors {
  static const lightBackground = Color(0xFFF5F6F8);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFEEF1F5);
  static const lightTextPrimary = Color(0xFF181C20);
  static const lightTextSecondary = Color(0xFF5A626E);
  static const lightTextTertiary = Color(0xFF7B8492);
  static const lightDivider = Color(0xFFE5E8EE);
  static const lightBrand = Color(0xFF0E7490);
  static const lightBrandSoft = Color(0xFFE6F4F8);

  static const darkBackground = Color(0xFF0E1013);
  static const darkSurface = Color(0xFF171A1F);
  static const darkSurfaceAlt = Color(0xFF21252C);
  static const darkTextPrimary = Color(0xFFF3F5F8);
  static const darkTextSecondary = Color(0xFFA7B0BC);
  static const darkTextTertiary = Color(0xFF7D8694);
  static const darkDivider = Color(0xFF2A2F38);
  static const darkBrand = Color(0xFF4FD1E0);
  static const darkBrandSoft = Color(0xFF132C33);

  static const success = Color(0xFF18985C);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFD12F2F);
}

class Palette {
  const Palette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.divider,
    required this.brand,
    required this.onBrand,
    required this.brandSoft,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color divider;
  final Color brand;
  final Color onBrand;
  final Color brandSoft;

  static const light = Palette(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    surfaceAlt: AppColors.lightSurfaceAlt,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    textTertiary: AppColors.lightTextTertiary,
    divider: AppColors.lightDivider,
    brand: AppColors.lightBrand,
    onBrand: Colors.white,
    brandSoft: AppColors.lightBrandSoft,
  );

  static const dark = Palette(
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    surfaceAlt: AppColors.darkSurfaceAlt,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textTertiary: AppColors.darkTextTertiary,
    divider: AppColors.darkDivider,
    brand: AppColors.darkBrand,
    onBrand: Color(0xFF0A1418),
    brandSoft: AppColors.darkBrandSoft,
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

abstract final class AppType {
  static const pageTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
  static const sectionTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );
  static const cardTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );
  static const body = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
  static const secondary = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );
  static const caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );
}

abstract final class AppSpace {
  static const pageMargin = 16.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const radiusCard = 18.0;
  static const radiusButton = 12.0;
  static const radiusPill = 999.0;
}

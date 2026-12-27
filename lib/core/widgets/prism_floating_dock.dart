import 'package:flutter/material.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

/// 原生 prism_ui 液态玻璃悬浮导航 Dock（与 FlClash 同款组件）。
/// 内置可拖拽弹性液态玻璃透镜（liquid_glass.frag 实时折射 + 弹簧阻尼形变）。
class PrismFloatingDock extends StatelessWidget {
  const PrismFloatingDock({
    super.key,
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static double insetOf(BuildContext context) =>
      prism.NavigationDock.insetOf(context);

  // 24×24 矢量图标（匹配 prism_ui 选中/未选中双态渲染）
  static const _dashboardGlyph = Glyph([
    GlyphBox(3.5, 3.5, 10.5, 10.5, 2.2),
    GlyphBox(13.5, 3.5, 20.5, 10.5, 2.2),
    GlyphBox(3.5, 13.5, 10.5, 20.5, 2.2),
    GlyphBox(13.5, 13.5, 20.5, 20.5, 2.2),
  ]);

  static const _logsGlyph = Glyph([
    GlyphBox(4.5, 3, 19.5, 21, 2.6),
    GlyphPolyline([
      GlyphVertex(8, 8.5),
      GlyphVertex(16, 8.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8, 12.5),
      GlyphVertex(16, 12.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8, 16.5),
      GlyphVertex(13, 16.5),
    ], role: GlyphRole.detail),
  ]);

  static const _settingsGlyph = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 6.5),
      GlyphVertex(20, 6.5),
    ], role: GlyphRole.line),
    GlyphCircle(9, 6.5, 2.1, role: GlyphRole.line, solid: true),
    GlyphPolyline([
      GlyphVertex(4, 12),
      GlyphVertex(20, 12),
    ], role: GlyphRole.line),
    GlyphCircle(15.5, 12, 2.1, role: GlyphRole.line, solid: true),
    GlyphPolyline([
      GlyphVertex(4, 17.5),
      GlyphVertex(20, 17.5),
    ], role: GlyphRole.line),
    GlyphCircle(10.5, 17.5, 2.1, role: GlyphRole.line, solid: true),
  ]);

  static const _destinations = [
    prism.NavigationDockDestination(glyph: _dashboardGlyph, label: '面板'),
    prism.NavigationDockDestination(glyph: _logsGlyph, label: '日志'),
    prism.NavigationDockDestination(glyph: _settingsGlyph, label: '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    return prism.NavigationDock(
      destinations: _destinations,
      selectedIndex: currentIndex,
      onSelected: onSelected,
    );
  }
}

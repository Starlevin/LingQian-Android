import 'package:flutter/material.dart';

import '../../core/theme/design_tokens.dart';
import '../../core/widgets/prism_floating_dock.dart';
import '../../core/widgets/prism_glass.dart';
import '../../state/appearance_controller.dart';
import '../../state/lingqian_controller.dart';
import '../../state/update_controller.dart';
import '../home/home_page.dart';
import '../logs/logs_page.dart';
import '../settings/settings_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.controller,
    required this.appearance,
    required this.updateController,
  });

  final LingQianController controller;
  final AppearanceController appearance;
  final UpdateController updateController;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.refreshAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.refreshAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final dockInset = PrismFloatingDock.insetOf(context);

    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.controller,
        widget.appearance,
        widget.updateController,
      ]),
      builder: (context, _) {
        final banner = widget.controller.bannerMessage;
        final tier = widget.appearance.glassTier;

        return Scaffold(
          backgroundColor: p.background,
          body: Stack(
            children: [
              // 列表全高滚动，通过 MediaQuery.padding.bottom 下发原生 NavigationDock 留白，
              // 让页面内容从液态玻璃 Dock 下方滚过产生实时 Shader 折射，滚到底部又完整露出。
              MediaQuery(
                data: media.copyWith(
                  padding: media.padding.copyWith(bottom: dockInset),
                ),
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    HomePage(
                      controller: widget.controller,
                      glassTier: tier,
                      updateController: widget.updateController,
                      onOpenSettings: () => setState(() => _tabIndex = 2),
                    ),
                    LogsPage(controller: widget.controller),
                    SettingsPage(
                      controller: widget.controller,
                      appearance: widget.appearance,
                      updateController: widget.updateController,
                    ),
                  ],
                ),
              ),

              // 顶部悬浮 prism_ui 液态玻璃通知条
              Positioned(
                top: media.padding.top + 8,
                left: 16,
                right: 16,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: banner == null
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          key: ValueKey(banner),
                          onTap: widget.controller.dismissBanner,
                          child: PrismGlassSurface(
                            tier: tier,
                            thick: true,
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    widget.controller.bannerIsError
                                        ? Icons.error_outline_rounded
                                        : Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: widget.controller.bannerIsError
                                        ? AppColors.danger
                                        : p.brand,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      banner,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.secondary.copyWith(
                                        color: p.textPrimary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ),

              // 底部悬浮 prism_ui 原生液态玻璃 NavigationDock（内部已处理底部安全区与阴影留白）
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: PrismFloatingDock(
                  currentIndex: _tabIndex,
                  onSelected: (i) => setState(() => _tabIndex = i),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

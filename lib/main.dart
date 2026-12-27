import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'core/theme/app_theme.dart';
import 'core/theme/design_tokens.dart';
import 'core/widgets/prism_glass.dart';
import 'features/shell/app_shell.dart';
import 'state/appearance_controller.dart';
import 'state/lingqian_controller.dart';
import 'state/update_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('LingQian uncaught: $error');
    return true;
  };
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // 首帧前预读取主题与玻璃档位，避免从浅色闪烁到深色
  final appearance = AppearanceController();
  await appearance.load();
  runApp(LingQianApp(appearance: appearance));
}

class LingQianApp extends StatefulWidget {
  const LingQianApp({super.key, required this.appearance});

  final AppearanceController appearance;

  @override
  State<LingQianApp> createState() => _LingQianAppState();
}

class _LingQianAppState extends State<LingQianApp> {
  late final LingQianController _controller;
  late final AppearanceController _appearance;
  late final UpdateController _update;

  @override
  void initState() {
    super.initState();
    _controller = LingQianController();
    _appearance = widget.appearance;
    _update = UpdateController()..initAndAutoCheck();
  }

  @override
  void dispose() {
    _controller.dispose();
    _appearance.dispose();
    _update.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _appearance,
      builder: (context, _) {
        final tier = _appearance.glassTier;
        return MaterialApp(
          title: '领签 LingQian',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: _appearance.themeMode,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            final p = Palette.of(context);
            final size = MediaQuery.sizeOf(context);
            final overlay = brightness == Brightness.light
                ? SystemUiOverlayStyle.dark.copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: Colors.transparent,
                  )
                : SystemUiOverlayStyle.light.copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: Colors.transparent,
                  );

            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: prism.Theme(
                data: buildPrismTheme(brightness),
                child: DefaultTextStyle(
                  style: TextStyle(
                    color: p.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                  child: prism.ViewScope(
                    size: size,
                    isMobile: size.width < 600,
                    child: prism.LiquidGlassScope(
                      enabled: tier != GlassTier.off,
                      quality: tier == GlassTier.ultra
                          ? prism.LiquidGlassQuality.ultra
                          : prism.LiquidGlassQuality.standard,
                      child: prism.LiquidGlassHost(
                        enabled: tier != GlassTier.off,
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
          home: AppShell(
            controller: _controller,
            appearance: _appearance,
            updateController: _update,
          ),
        );
      },
    );
  }
}
